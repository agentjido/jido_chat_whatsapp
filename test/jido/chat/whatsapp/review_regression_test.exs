defmodule Jido.Chat.WhatsApp.ReviewRegressionTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias Amarula.Address
  alias Jido.Chat.WhatsApp.Message
  alias Jido.Chat.WhatsApp.Transport.AmarulaClient

  test "failed sends never log message bodies, recipients or media bytes" do
    dead = spawn(fn -> :ok end)
    ref = Process.monitor(dead)
    assert_receive {:DOWN, ^ref, :process, ^dead, _}

    log =
      capture_log(fn ->
        assert {:error, _} = AmarulaClient.send_text(dead, "15550001111@s.whatsapp.net", "SECRET-BODY", [])
        assert {:error, _} = AmarulaClient.send_media(dead, "15550001111@s.whatsapp.net", :image, "SECRET-BYTES", [])
      end)

    assert log =~ "WhatsApp send_text failed. Error data was redacted."
    assert log =~ "WhatsApp send_media failed. Error data was redacted."
    refute log =~ "SECRET"
    refute log =~ "15550001111"
  end

  test "an address of an unsupported kind maps to no JID instead of raising" do
    odd = %Address{user: "123", kind: :unsupported, server: "newsletter"}

    assert Message.address_to_jid(odd) == nil

    msg = %Amarula.Msg{
      id: "odd",
      channel: Address.pn("15551234567"),
      from: odd,
      type: :text,
      content: "hi",
      raw: nil
    }

    assert %{channel_jid: "15551234567@s.whatsapp.net", from_jid: nil, text: "hi"} = Message.to_payload(msg)
  end

  test "an Amarula edit keeps its new text" do
    edit = %Amarula.Msg{
      id: "e1",
      type: :edit,
      channel: Address.pn("15551234567"),
      from: Address.pn("15550002222"),
      content: %Amarula.Content.Edit{key: {Address.pn("15551234567"), "m-1", false}, text: "new text"},
      raw: nil
    }

    assert %{type: :edit, text: "new text"} = Message.to_payload(edit)
  end
end
