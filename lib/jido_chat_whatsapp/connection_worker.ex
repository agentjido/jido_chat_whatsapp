defmodule Jido.Chat.WhatsApp.ConnectionWorker do
  @moduledoc false
  use GenServer
  alias Jido.Chat.WhatsApp.Source

  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts), do: GenServer.start_link(__MODULE__, opts)

  @impl true
  def init(opts) do
    # The Sensor stops this worker with an exit signal; trap it so the connection stops too.
    Process.flag(:trap_exit, true)
    client = Keyword.fetch!(opts, :client)
    sensor = Keyword.fetch!(opts, :sensor)
    transport = Keyword.get(opts, :transport, client.transport)
    config = Keyword.get(opts, :config, %{profile: client.config[:profile]})

    connect_opts =
      Keyword.get(opts, :connect_opts, []) |> Keyword.put(:parent_pid, self()) |> Keyword.put(:parent, self())

    with {:ok, conn} <- transport.connect(config, connect_opts) do
      {:ok, %{client: client, sensor: sensor, transport: transport, conn: conn, last_result: nil}}
    end
  end

  @impl true
  def handle_info({:amarula, :messages_upsert, _data} = event, state) do
    result = Source.emit(state.client, state.sensor, event)
    {:noreply, %{state | last_result: result}}
  end

  def handle_info(_event, state), do: {:noreply, state}

  @impl true
  def terminate(_reason, %{transport: transport, conn: conn}) do
    if function_exported?(transport, :stop, 2), do: transport.stop(conn, [])
    :ok
  end
end
