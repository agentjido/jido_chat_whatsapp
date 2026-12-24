defmodule Jido.Chat.WhatsApp.NormalizerTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.Signal.{MessageReceived, NormalizationFailed, ReactionAdded, ReactionRemoved}

  @dm "15551234567@s.whatsapp.net"
  @sender "15557654321@s.whatsapp.net"
  @group "12036302@g.us"

  setup do
    %{client: Jido.Chat.Client.new!(Jido.Chat.WhatsApp.Adapter, id: "whatsapp-normalizer")}
  end

  test "normalizes an Amarula upsert batch in order", %{client: client} do
    first = %Amarula.Msg{
      id: "m1",
      type: :text,
      content: "first",
      channel: %Amarula.Address{user: "12036302", kind: :group},
      from: %Amarula.Address{user: "15557654321", kind: :pn},
      timestamp: 1_706_745_600_000,
      raw: nil
    }

    second = %{id: "m2", channel_jid: @dm, from_jid: @sender, type: "text", text: "second", quoted: %{id: "m0"}}

    assert {:ok, delivery} = Jido.Chat.normalize(client, {:amarula, :messages_upsert, %{messages: [first, second]}})
    assert [group_signal, dm_signal] = delivery.signals

    assert group_signal.type == MessageReceived.type()
    assert group_signal.data["room_id"] == @group
    assert group_signal.data["text"] == "first"
    assert group_signal.data["conversation_kind"] == "group"
    assert group_signal.data["sender"] == %{"id" => @sender}
    assert group_signal.data["timestamp"] == "2024-02-01T00:00:00.000Z"

    assert dm_signal.data["message_id"] == "m2"
    assert dm_signal.data["reply_to_id"] == "m0"
    assert dm_signal.data["conversation_kind"] == "direct"
    refute Map.has_key?(dm_signal.data, "timestamp")
  end

  test "reads second-based and string timestamps", %{client: client} do
    assert {:ok, %{signals: [signal]}} = Jido.Chat.normalize(client, message(%{timestamp: 1_706_745_600}))
    assert signal.data["timestamp"] == "2024-02-01T00:00:00Z"

    assert {:ok, %{signals: [signal]}} = Jido.Chat.normalize(client, message(%{"timestamp" => "1706745600"}))
    assert signal.data["timestamp"] == "2024-02-01T00:00:00Z"
  end

  test "describes media with an opaque client resource reference", %{client: client} do
    content = %{
      kind: :document,
      mimetype: "application/pdf",
      file_name: "report.pdf",
      caption: "Q4",
      media_key: "secret"
    }

    assert {:ok, %{signals: [signal]}} =
             Jido.Chat.normalize(client, message(%{type: :media, text: nil, content: content}))

    assert signal.data["text"] == "Q4"
    assert [media] = signal.data["media"]
    assert media["kind"] == "file"
    assert media["media_type"] == "application/pdf"
    assert media["name"] == "report.pdf"

    assert %{"client_id" => "whatsapp-normalizer", "kind" => "media", "id" => "whatsapp:media:" <> _} =
             media["resource_ref"]

    refute inspect(signal) =~ "secret"
  end

  @tag requirement: "reaction removals are delivered as ReactionRemoved facts"
  test "emits reaction added and removed facts", %{client: client} do
    added = %{type: :reaction, from_jid: @sender, content: %{key: %{jid: @dm, id: "m1"}, emoji: "👍"}}
    removed = %{type: "reaction", from_jid: @sender, content: %{"key" => %{"jid" => @dm, "id" => "m1"}, "emoji" => ""}}

    assert {:ok, %{signals: [add, remove]}} = Jido.Chat.normalize(client, [added, removed])
    assert add.type == ReactionAdded.type()
    assert add.data["reaction"] == "👍"
    assert add.data["actor_id"] == @sender
    assert add.data["message_id"] == "m1"
    assert remove.type == ReactionRemoved.type()
    assert remove.data["room_id"] == @dm
    assert remove.data["reaction"] == nil
  end

  test "reads reactions from Amarula messages with message reference keys", %{client: client} do
    reaction = %Amarula.Msg{
      id: "r1",
      type: :reaction,
      channel: %Amarula.Address{user: "12036302", kind: :group},
      from: %Amarula.Address{user: "15557654321", kind: :pn},
      content: %Amarula.Content.Reaction{key: {@group, "m1", false, @sender}, emoji: "🎉"},
      raw: nil
    }

    assert {:ok, %{signals: [signal]}} =
             Jido.Chat.normalize(client, {:amarula, :messages_upsert, %{messages: [reaction]}})

    assert signal.type == ReactionAdded.type()
    assert signal.data["room_id"] == @group
    assert signal.data["message_id"] == "m1"
    assert signal.data["actor_id"] == @sender
    assert signal.data["reaction"] == "🎉"
  end

  test "reports unsupported, incomplete, and malformed items without dropping the batch", %{client: client} do
    items = [
      %{id: "e1", type: :revoke, channel_jid: @dm},
      %{id: "e2", type: :text, text: "no room"},
      %{type: :text, channel_jid: @dm, text: "no id"},
      %{id: "e4", type: :reaction, content: %{}},
      42
    ]

    assert {:ok, %{signals: signals}} = Jido.Chat.normalize(client, items)
    assert Enum.all?(signals, &(&1.type == NormalizationFailed.type()))

    assert Enum.map(signals, &{&1.data["item_index"], &1.data["code"]}) == [
             {0, "unsupported_item"},
             {1, "invalid_item"},
             {2, "invalid_item"},
             {3, "invalid_item"},
             {4, "unsupported_item"}
           ]

    assert Enum.at(signals, 2).data["room_id"] == @dm
  end

  test "gives the same delivery the same identity and different input a new one", %{client: client} do
    assert {:ok, first} = Jido.Chat.normalize(client, message(%{}))
    assert {:ok, again} = Jido.Chat.normalize(client, message(%{}))
    assert {:ok, other} = Jido.Chat.normalize(client, message(%{id: "other"}))
    assert first.id == again.id
    refute first.id == other.id
  end

  test "rejects an upsert whose messages are not a list", %{client: client} do
    assert {:error, %Jido.Chat.Errors.Contract{code: :invalid_delivery}} =
             Jido.Chat.normalize(client, {:amarula, :messages_upsert, %{messages: :bad}})
  end

  defp message(attrs), do: Map.merge(%{id: "m1", channel_jid: @dm, from_jid: @sender, type: :text, text: "hi"}, attrs)
end
