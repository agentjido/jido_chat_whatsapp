defmodule Jido.Chat.WhatsApp.OperationsTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.WhatsApp.{Adapter, Operations}

  defmodule RecordingTransport do
    @moduledoc false
    @behaviour Jido.Chat.WhatsApp.Transport

    def connect(_config, _opts), do: {:error, :unused}
    def download_media(_media), do: {:error, :unused}
    def request_pairing_code(_conn, _phone, _opts), do: {:error, :unused}

    def resolve_conn(opts) do
      case Keyword.fetch(opts, :conn) do
        {:ok, conn} -> {:ok, conn}
        :error -> {:error, :missing_profile}
      end
    end

    def send_text(conn, jid, text, opts), do: reply(conn, {:send_text, jid, text, opts}, "text-1")
    def send_media(conn, jid, type, data, opts), do: reply(conn, {:send_media, jid, type, data, opts}, "media-1")
    def send_edit(conn, ref, text), do: reply(conn, {:send_edit, ref, text}, "edit-1")
    def send_revoke(conn, ref), do: reply(conn, {:send_revoke, ref}, "revoke-1")
    def send_reaction(conn, ref, emoji), do: reply(conn, {:send_reaction, ref, emoji}, "reaction-1")

    def send_chatstate(conn, jid, state) do
      send(conn, {:transport, {:send_chatstate, jid, state}})
      :ok
    end

    defp reply(conn, call, id) do
      send(conn, {:transport, call})
      Process.get({__MODULE__, :result}, {:ok, id})
    end
  end

  defmodule FailingTransport do
    @moduledoc false
    def resolve_conn(_opts), do: {:ok, :conn}
    def send_text(_conn, _jid, _text, _opts), do: {:error, :rate_limited}
    def send_chatstate(_conn, _jid, _state), do: {:error, :closed}
    def send_reaction(_conn, _ref, _emoji), do: {:error, :closed}
  end

  @jid "15551234567@s.whatsapp.net"

  setup do
    client = Jido.Chat.Client.new!(Adapter, id: "whatsapp-ops", transport: RecordingTransport, config: [conn: self()])
    %{client: client}
  end

  @tag requirement: "a send to a bare phone number is reported as sent"
  test "adds the WhatsApp user server to bare phone numbers and quotes replies", %{client: client} do
    assert {:ok, sent} = Jido.Chat.send_text(client, "15551234567", "hello", reply_to_id: "orig-1")

    assert_received {:transport, {:send_text, @jid, "hello", [quoted: {"orig-1", @jid}]}}

    assert sent.data["result"] == %{
             "id" => "text-1",
             "room_id" => "15551234567",
             "text" => "hello",
             "status" => "sent",
             "reply_to_id" => "orig-1"
           }

    assert {:ok, edited} = Jido.Chat.edit_message(client, "15551234567", "text-1", "fixed")
    assert edited.data["result"]["room_id"] == "15551234567"
  end

  test "keeps group JIDs unchanged", %{client: client} do
    assert {:ok, _} = Jido.Chat.send_text(client, "12036302@g.us", "hi group")
    assert_received {:transport, {:send_text, "12036302@g.us", "hi group", []}}
  end

  test "sends base64 files as documents unless the request asks for an image", %{client: client} do
    source = %{"content_base64" => Base.encode64("PDF"), "filename" => "report.pdf"}

    assert {:ok, sent} = Jido.Chat.send_file(client, @jid, source, caption: "Q4")
    assert_received {:transport, {:send_media, @jid, :document, "PDF", opts}}
    assert opts[:caption] == "Q4"
    assert opts[:file_name] == "report.pdf"
    assert sent.data["result"]["text"] == "Q4"

    image = %{"content_base64" => Base.encode64("PNG"), "filename" => "a.png"}
    assert {:ok, sent} = Jido.Chat.send_file(client, @jid, image, media_kind: :image)
    assert_received {:transport, {:send_media, @jid, :image, "PNG", [file_name: "a.png"]}}
    assert sent.data["result"]["text"] == ""
  end

  test "rejects empty or invalid base64 file content before contacting the transport", %{client: client} do
    for content <- ["", "not base64!"] do
      source = %{"content_base64" => content, "filename" => "x.bin"}
      assert {:error, _} = Jido.Chat.send_file(client, @jid, source)
    end

    refute_received {:transport, _}
  end

  test "reads local file sources and names the media after the file", %{client: client} do
    path = Path.join(System.tmp_dir!(), "jido_whatsapp_ops_#{System.unique_integer([:positive])}.txt")
    File.write!(path, "local bytes")
    on_exit(fn -> File.rm(path) end)

    assert {:ok, _} =
             Operations.invoke(
               :send_file,
               client,
               request(%{"room_id" => @jid, "source" => %{"kind" => "file", "id" => path}}),
               []
             )

    assert_received {:transport, {:send_media, @jid, :document, "local bytes", [file_name: name]}}
    assert name == Path.basename(path)

    missing = %{"kind" => "file", "id" => path <> ".missing"}

    assert {:error, {:not_attempted, :enoent}} =
             Operations.invoke(:send_file, client, request(%{"room_id" => @jid, "source" => missing}), [])

    assert {:error, {:not_attempted, :invalid_file_source}} =
             Operations.invoke(:send_file, client, request(%{"room_id" => @jid, "source" => %{}}), [])
  end

  test "edits and deletes the caller's own messages", %{client: client} do
    assert {:ok, edited} = Jido.Chat.edit_message(client, @jid, "m1", "fixed")
    assert_received {:transport, {:send_edit, {@jid, "m1", true}, "fixed"}}
    assert edited.data["result"]["status"] == "updated"

    assert {:ok, deleted} = Jido.Chat.delete_message(client, @jid, "m1")
    assert_received {:transport, {:send_revoke, {@jid, "m1", true}}}
    assert deleted.data["result"] == %{"acknowledged" => true}
  end

  test "adds a reaction and removes it with an empty emoji", %{client: client} do
    assert {:ok, added} = Jido.Chat.add_reaction(client, @jid, "m1", "👍")
    assert_received {:transport, {:send_reaction, {@jid, "m1", false}, "👍"}}
    assert added.data["result"] == %{"acknowledged" => true}

    assert {:ok, _} = Jido.Chat.remove_reaction(client, @jid, "m1", "👍")
    assert_received {:transport, {:send_reaction, {@jid, "m1", false}, ""}}
  end

  test "sends the composing chat state for typing", %{client: client} do
    assert {:ok, typing} = Jido.Chat.start_typing(client, "15551234567")
    assert_received {:transport, {:send_chatstate, @jid, :composing}}
    assert typing.data["result"] == %{"acknowledged" => true}
  end

  test "answers metadata and direct rooms locally with conversation kinds", %{client: client} do
    assert {:ok, direct} = Jido.Chat.fetch_metadata(client, "15551234567")
    assert direct.data["result"] == %{"id" => @jid, "kind" => "direct"}

    assert {:ok, group} = Jido.Chat.fetch_metadata(client, "12036302@g.us")
    assert group.data["result"] == %{"id" => "12036302@g.us", "kind" => "group"}

    {:ok, open} =
      Jido.Chat.Signal.OpenDm.new(%{"client_id" => client.id, "request_id" => "r1", "user_id" => "15551234567"},
        source: client.source
      )

    assert {:ok, dm} = Jido.Chat.execute(client, open)
    assert dm.data["result"] == %{"id" => @jid, "kind" => "direct"}

    refute_received {:transport, _}
  end

  test "returns transport errors unchanged" do
    client = Jido.Chat.Client.new!(Adapter, id: "whatsapp-fail", transport: FailingTransport)

    assert {:error, :rate_limited} =
             Operations.invoke(:send_message, client, request(%{"room_id" => @jid, "text" => "x"}), [])

    assert {:error, :closed} = Operations.invoke(:start_typing, client, request(%{"room_id" => @jid}), [])

    assert {:error, :closed} =
             Operations.invoke(
               :add_reaction,
               client,
               request(%{"room_id" => @jid, "message_id" => "m1", "reaction" => "x"}),
               []
             )
  end

  test "reports a send without a running connection as not attempted" do
    client = Jido.Chat.Client.new!(Adapter, id: "whatsapp-noconn", transport: RecordingTransport)

    assert {:error, %Jido.Chat.Error{signal: failed}} = Jido.Chat.send_text(client, @jid, "x")
    assert failed.data["outcome"] == "not_attempted"
  end

  test "rejects a provider id that does not form a valid message result", %{client: client} do
    Process.put({RecordingTransport, :result}, {:ok, ""})

    assert {:error, :invalid_provider_result} =
             Operations.invoke(:send_message, client, request(%{"room_id" => @jid, "text" => "x"}), [])
  end

  test "does not attempt unsupported operations or foreign clients", %{client: client} do
    assert {:error, {:not_attempted, :unsupported}} = Operations.invoke(:stream_text, client, request(%{}), [])

    foreign = %{client | adapter: Jido.Chat.WhatsApp}
    assert {:error, {:not_attempted, :unsupported}} = Operations.invoke(:send_message, foreign, request(%{}), [])
  end

  defp request(data), do: %{data: data}
end
