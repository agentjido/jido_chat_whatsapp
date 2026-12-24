defmodule Jido.Chat.WhatsApp.SourceTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.Signal.MessageReceived
  alias Jido.Chat.WhatsApp.{Adapter, Source}

  defmodule SocketTransport do
    @moduledoc false
    def connect(%{profile: "refused"}, _opts), do: {:error, :connection_refused}

    def connect(config, opts) do
      conn = spawn(fn -> Process.sleep(:infinity) end)
      send(Keyword.fetch!(opts, :owner), {:connected, config, conn, Keyword.fetch!(opts, :parent_pid)})
      {:ok, conn}
    end

    def stop(conn, _opts) do
      Process.exit(conn, :kill)
      :ok
    end
  end

  test "is a push source for the WhatsApp fact types" do
    assert Source.mode() == :push

    assert Source.signal_types() == [
             "jido.chat.message.received",
             "jido.chat.reaction.added",
             "jido.chat.reaction.removed",
             "jido.chat.normalization.failed"
           ]
  end

  test "keys sources by profile without exposing it" do
    sales = client("sales")
    assert Source.key(sales, []) == Source.key(client("sales"), [])
    refute Source.key(sales, []) == Source.key(client("support"), [])
    refute Source.key(sales, []) =~ "sales"
  end

  @tag requirement: "stopping the Sensor stops the linked-device connection"
  test "pushes linked-device messages to the Sensor and stops the connection with it" do
    {:ok, sensor} =
      Jido.Chat.Sensor.start_link(
        client: client("sales"),
        source: Source,
        emit: "jido.chat.**",
        dispatch: {:pid, target: self()},
        options: [connect_opts: [owner: self()]]
      )

    assert_receive {:connected, %{profile: "sales"}, conn, worker}

    send(worker, {:amarula, :connection_update, %{connection: :open}})

    send(
      worker,
      {:amarula, :messages_upsert,
       %{messages: [%{id: "m1", channel_jid: "15551234567@s.whatsapp.net", type: :text, text: "hi"}]}}
    )

    assert_receive {:signal, %Jido.Signal{type: type, data: %{"message_id" => "m1", "text" => "hi"}}}
    assert type == MessageReceived.type()

    ref = Process.monitor(conn)
    :ok = GenServer.stop(sensor)
    assert_receive {:DOWN, ^ref, :process, ^conn, _}
  end

  test "reports a refused connection as a start error" do
    Process.flag(:trap_exit, true)

    assert {:error, :connection_refused} =
             Source.start_link(client("refused"), self(), [])
  end

  defp client(profile),
    do: Jido.Chat.Client.new!(Adapter, id: "whatsapp-source", transport: SocketTransport, config: [profile: profile])
end
