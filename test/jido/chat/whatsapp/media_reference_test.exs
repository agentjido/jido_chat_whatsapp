defmodule Jido.Chat.WhatsApp.MediaReferenceTest do
  use ExUnit.Case, async: true
  import Jido.Chat.WhatsApp.TestHelpers

  alias Jido.Chat.WhatsApp.ProtocolStub, as: Protocol

  alias Jido.Chat.{EventEnvelope, WebhookRequest}
  alias Jido.Chat.WhatsApp.Adapter
  alias Jido.Chat.WhatsApp.Transport.AmarulaClient

  defmodule Transport do
    def connect(config, opts) do
      send(config.test_pid, {:receiver, opts[:parent]})
      {:ok, config.conn}
    end

    def stop(_, _), do: :ok
    def account_jids(_), do: {:ok, []}
    defdelegate resolve_conn(opts), to: AmarulaClient
    defdelegate media_reference(conn, media), to: AmarulaClient
    defdelegate resolve_media_reference(conn, reference), to: AmarulaClient

    def download_media(media) do
      send(self(), {:download, media})
      {:ok, "downloaded bytes"}
    end
  end

  defmodule UnsupportedTransport do
    defdelegate resolve_conn(opts), to: AmarulaClient
  end

  defp protocol(profile, secret) do
    state = %{profile: profile, creds: %{signed_identity_key: %{private: secret}}}
    Protocol.start_supervised!(state)
  end

  defp payload(kind \\ :image) do
    %{
      id: "media-1",
      channel_jid: "15550001@s.whatsapp.net",
      from_jid: "15550002@s.whatsapp.net",
      type: :media,
      timestamp: 1_700_000_000,
      unrelated: %{secret: "unrelated-secret"},
      content: %{
        kind: kind,
        caption: "Attachment caption",
        file_name: "attachment",
        file_length: 16,
        direct_path: "/mms/private-download-path",
        media_key: :binary.copy(<<255>>, 32),
        file_sha256: :binary.copy(<<254>>, 32),
        file_enc_sha256: :binary.copy(<<253>>, 32)
      }
    }
  end

  test "normalization emits only an opaque reference and fetching restores each provider kind" do
    conn = protocol("one", :crypto.strong_rand_bytes(32))

    for {kind, public_kind} <- [image: :image, video: :video, audio: :audio, document: :file, sticker: :image] do
      assert {:ok, incoming} = Adapter.transform_incoming(payload(kind), conn: conn, transport: Transport)
      assert [media] = incoming.media
      assert media.kind == public_kind
      assert media.filename == "attachment"
      assert media.size_bytes == 16
      assert incoming.text == "Attachment caption"
      assert "whatsapp://media/v1/" <> _ = media.url
      assert media.metadata == %{file_id: media.url}
      assert incoming.raw == facts(payload(kind))
      refute inspect(incoming) =~ "private-download-path"
      refute inspect(incoming) =~ "media_key"
      refute inspect(incoming) =~ "unrelated-secret"

      for reference <- [media.url, media, %{url: media.url}, %{"metadata" => %{"file_id" => media.url}}] do
        assert {:ok, "downloaded bytes"} = Adapter.fetch_media(reference, conn: conn, transport: Transport)
        assert_received {:download, %Amarula.Content.Media{kind: ^kind} = descriptor}
        assert descriptor.media_key == payload(kind).content.media_key
        assert descriptor.file_enc_sha256 == payload(kind).content.file_enc_sha256
      end
    end
  end

  defp facts(payload) do
    %{channel_jid: payload.channel_jid, from_jid: payload.from_jid, timestamp: payload.timestamp}
  end

  test "manual sealed media projects normalized DM and group facts into both public maps" do
    conn = protocol("facts", :crypto.strong_rand_bytes(32))

    for {room, type} <- [{"15550001@s.whatsapp.net", :dm}, {"12000001@g.us", :group}] do
      input = %{payload() | channel_jid: room, timestamp: "1700000000"}
      expected = %{channel_jid: room, from_jid: input.from_jid, timestamp: 1_700_000_000}
      assert {:ok, incoming} = Adapter.transform_incoming(input, conn: conn, transport: Transport)
      assert incoming.raw == expected
      assert incoming.external_room_id == room
      assert incoming.external_user_id == expected.from_jid
      assert incoming.chat_type == type
      assert incoming.timestamp == expected.timestamp

      request = WebhookRequest.new(%{adapter_name: :whatsapp, payload: input})
      assert {:ok, %EventEnvelope{} = envelope} = Adapter.parse_event(request, conn: conn, transport: Transport)
      assert envelope.raw == expected
      assert envelope.payload.raw == expected
      refute inspect(envelope) =~ "private-download-path"
      refute inspect(envelope) =~ "media_key"
      refute inspect(envelope) =~ "unrelated-secret"
    end
  end

  test "linked-device ingress carries audio roles through serialized events and private downloads" do
    profile = "audio-roles"
    conn = protocol(profile, :crypto.strong_rand_bytes(32))

    start_worker(%{profile: profile, conn: conn, test_pid: self(), sync_history: false},
      bridge_id: "audio-media",
      sink_mfa: sink(:ingress),
      transport: Transport
    )

    assert_receive {:receiver, receiver}

    audio_cases =
      for mime <- ["audio/ogg", nil],
          {ptt, role} <- [{true, :voice_note}, {false, :audio_file}, {nil, :audio_file}],
          do: {:audio, :audio, mime, ptt, role}

    cases = audio_cases ++ [{:image, :image, "image/jpeg", nil, nil}, {:document, :file, "audio/ogg", nil, nil}]

    for {{provider_kind, kind, mime, ptt, role}, index} <- Enum.with_index(cases) do
      content =
        struct!(
          Amarula.Content.Media,
          Map.merge(payload(provider_kind).content, %{mimetype: mime, ptt: ptt, seconds: 9})
        )

      msg =
        message(
          id: "media-#{index}",
          type: :media,
          raw: %{private_key: "private-raw-value", connection: self()},
          channel: "15550001@s.whatsapp.net",
          from: "15550002@s.whatsapp.net",
          timestamp: 1_700_000_000,
          content: content
        )

      send(receiver, {:amarula, :messages_upsert, %{messages: [msg]}})
      assert_receive {:ingress, %EventEnvelope{event_type: :message, payload: incoming} = envelope}, 1_000
      assert incoming.external_message_id == msg.id
      assert [%Jido.Chat.Media{kind: ^kind, audio_role: ^role, media_type: ^mime, duration: 9} = media] = incoming.media
      assert "whatsapp://media/v1/" <> _ = media.url
      assert media.metadata == %{file_id: media.url}

      serialized = EventEnvelope.to_map(envelope)
      encoded = Jason.encode!(serialized)
      public = Jason.decode!(encoded)
      assert [entry] = public["payload"]["media"]
      assert entry["kind"] == Atom.to_string(kind)
      assert entry["audio_role"] == if(role, do: Atom.to_string(role))
      assert entry["media_type"] == mime
      assert entry["duration"] == 9
      assert entry["url"] == media.url

      refute encoded =~ "private-download-path"
      refute encoded =~ "private-raw-value"
      refute encoded =~ "media_key"
      refute encoded =~ "file_sha256"
      refute encoded =~ "file_enc_sha256"
      refute encoded =~ "private_key"
      refute encoded =~ "Amarula"
      refute encoded =~ inspect(self())

      assert %Jido.Chat.Media{kind: ^kind, audio_role: ^role} = Jido.Chat.Media.new(entry)

      restored = EventEnvelope.from_map(serialized)
      assert [%Jido.Chat.Media{kind: ^kind, audio_role: ^role, url: reference}] = restored.payload.media
      assert {:ok, "downloaded bytes"} = Adapter.fetch_media(reference, conn: conn, transport: Transport)
      assert_received {:download, %Amarula.Content.Media{kind: ^provider_kind, ptt: ^ptt, seconds: 9} = descriptor}
      assert descriptor.media_key == content.media_key
      assert descriptor.file_enc_sha256 == content.file_enc_sha256
    end
  end

  test "missing sender and missing or malformed timestamps cannot add nested raw facts" do
    conn = protocol("missing-facts", :crypto.strong_rand_bytes(32))

    for timestamp <- [nil, "invalid", %{secret: "nested-secret"}, ["invalid"]] do
      input = %{payload() | from_jid: nil, timestamp: timestamp}
      assert {:ok, incoming} = Adapter.transform_incoming(input, conn: conn, transport: Transport)
      assert incoming.raw == %{channel_jid: input.channel_jid, from_jid: nil, timestamp: nil}
      assert incoming.timestamp == nil
      refute inspect(incoming) =~ "nested-secret"
    end

    for room <- [nil, %{}, "invalid"] do
      assert {:error, _} =
               Adapter.transform_incoming(%{payload() | channel_jid: room}, conn: conn, transport: Transport)
    end
  end

  test "references survive a fresh connection with restored credentials and reject other profiles or credentials" do
    secret = :crypto.strong_rand_bytes(32)
    conn = protocol("one", secret)
    assert {:ok, incoming} = Adapter.transform_incoming(payload(), conn: conn, transport: Transport)
    reference = hd(incoming.media).url
    GenServer.stop(conn)
    restored = protocol("one", secret)
    assert {:ok, "downloaded bytes"} = Adapter.fetch_media(reference, conn: restored, transport: Transport)
    assert_received {:download, _}

    for wrong <- [protocol("two", secret), protocol("one", :crypto.strong_rand_bytes(32))] do
      assert {:error, :invalid_media_reference} = Adapter.fetch_media(reference, conn: wrong, transport: Transport)
      refute_received {:download, _}
    end
  end

  test "previously sealed media descriptors without ptt remain downloadable" do
    secret = :crypto.strong_rand_bytes(32)
    conn = protocol("legacy-audio", secret)

    descriptor =
      Amarula.Content.Media
      |> struct!(payload(:audio).content)
      |> Map.delete(:ptt)

    assert {:ok, reference} = AmarulaClient.media_reference(conn, descriptor)
    assert {:ok, "downloaded bytes"} = Adapter.fetch_media(reference, conn: conn, transport: Transport)
    assert_received {:download, %Amarula.Content.Media{kind: :audio, ptt: nil} = restored}
    assert restored.media_key == descriptor.media_key
  end

  test "malformed and tampered references never download and missing credentials fail closed" do
    conn = protocol("one", :crypto.strong_rand_bytes(32))
    assert {:ok, incoming} = Adapter.transform_incoming(payload(), conn: conn, transport: Transport)
    "whatsapp://media/v1/" <> encoded = hd(incoming.media).url
    bytes = Base.url_decode64!(encoded, padding: false)
    <<first, rest::binary>> = bytes
    tampered = "whatsapp://media/v1/" <> Base.url_encode64(<<Bitwise.bxor(first, 1), rest::binary>>, padding: false)

    for ref <- [
          tampered,
          "whatsapp://media/v1/!",
          "whatsapp://media/v2/abc",
          "whatsapp://media/v1/" <> String.duplicate("a", 40_000)
        ] do
      assert {:error, :invalid_media_reference} = Adapter.fetch_media(ref, conn: conn, transport: Transport)
      refute_received {:download, _}
    end

    invalid = protocol("one", nil)

    assert {:error, :media_reference_unavailable} =
             Adapter.transform_incoming(payload(), conn: invalid, transport: Transport)

    assert {:error, :media_reference_unavailable} =
             Adapter.fetch_media(hd(incoming.media).url, conn: invalid, transport: Transport)
  end

  for room <- ["15550001@s.whatsapp.net", "12000001@g.us"] do
    @room room
    test "linked-device ingress preserves safe facts without download secrets for #{@room}" do
      conn = protocol("one", :crypto.strong_rand_bytes(32))

      start_worker(%{profile: "one", conn: conn, test_pid: self(), sync_history: false},
        bridge_id: "media",
        sink_mfa: sink(:ingress),
        transport: Transport
      )

      assert_receive {:receiver, receiver}

      message =
        message(
          id: "media-1",
          type: :media,
          raw: %{},
          channel: @room,
          timestamp: 1_700_000_000,
          from: "15550002@s.whatsapp.net",
          content: struct!(Amarula.Content.Media, payload().content)
        )

      send(receiver, {:amarula, :messages_upsert, %{messages: [message]}})
      assert_receive {:ingress, %EventEnvelope{event_type: :message, payload: incoming} = envelope}, 1_000
      expected = %{channel_jid: @room, from_jid: "15550002@s.whatsapp.net", timestamp: 1_700_000_000}
      assert envelope.raw == expected
      assert incoming.raw == expected
      refute inspect(envelope) =~ "private-download-path"
      refute inspect(envelope) =~ "media_key"
      assert incoming.chat_type == if(String.ends_with?(@room, "@g.us"), do: :group, else: :dm)
      assert {:ok, "downloaded bytes"} = Adapter.fetch_media(hd(incoming.media).url, conn: conn, transport: Transport)
      assert_received {:download, %Amarula.Content.Media{}}
    end
  end

  test "parse_event propagates normalization failures instead of exposing a raw descriptor" do
    request = WebhookRequest.new(%{adapter_name: :whatsapp, payload: payload()})

    assert {:error, :media_reference_unavailable} =
             Adapter.parse_event(request, conn: protocol("one", nil), transport: Transport)
  end

  test "binary download keys round-trip without leaking into references across varied inputs" do
    conn = protocol("randomized", :crypto.strong_rand_bytes(32))

    for size <- [0, 1, 255, 65_536, 10_000_000], _ <- 1..5 do
      content = %{payload().content | media_key: :crypto.strong_rand_bytes(32), file_length: size}

      assert {:ok, incoming} =
               Adapter.transform_incoming(%{payload() | content: content}, conn: conn, transport: Transport)

      ref = hd(incoming.media).url
      assert String.valid?(ref)
      assert {:ok, "downloaded bytes"} = Adapter.fetch_media(ref, conn: conn, transport: Transport)
      assert_received {:download, descriptor}
      assert descriptor.media_key == content.media_key
      assert descriptor.file_length == size
    end
  end

  test "failed listener sealing reports a sanitized lifecycle event and emits no media payload" do
    conn = protocol("broken", nil)

    start_worker(%{profile: "broken", conn: conn, test_pid: self()},
      bridge_id: "broken-media",
      sink_mfa: sink(:ingress),
      transport: Transport
    )

    assert_receive {:receiver, receiver}

    message =
      message(
        id: "media-1",
        type: :media,
        raw: %{},
        channel: "15550001@s.whatsapp.net",
        from: "15550002@s.whatsapp.net",
        content: struct!(Amarula.Content.Media, payload().content)
      )

    send(receiver, {:amarula, :messages_upsert, %{messages: [message]}})

    assert_receive {:ingress,
                    %EventEnvelope{event_type: :action, payload: %{metadata: %{event: :ingress_normalization_failed}}} =
                      event},
                   1_000

    refute inspect(event) =~ "media_key"
    refute_receive {:ingress, %EventEnvelope{}}
    refute_receive {:ingress, %{type: :media}}
  end

  test "oversized descriptors, dead connections and unsupported transports return errors" do
    conn = protocol("one", :crypto.strong_rand_bytes(32))
    oversized = put_in(payload(), [:content, :direct_path], "/" <> String.duplicate("x", 17_000))
    assert {:error, :invalid_media_reference} = Adapter.transform_incoming(oversized, conn: conn, transport: Transport)

    assert {:error, :media_reference_unsupported} =
             Adapter.transform_incoming(payload(), conn: conn, transport: UnsupportedTransport)

    GenServer.stop(conn)

    assert {:error, :media_reference_unavailable} =
             Adapter.transform_incoming(payload(), conn: conn, transport: Transport)
  end
end
