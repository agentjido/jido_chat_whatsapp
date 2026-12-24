defmodule Jido.Chat.WhatsApp.PairingTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias Jido.Chat.WhatsApp.Pairing
  alias Jido.Chat.WhatsApp.Transport.AmarulaClient

  defmodule FakeTransport do
    @behaviour Jido.Chat.WhatsApp.Transport

    def ensure_started(opts) do
      send(owner(opts), {:transport, :ensure_started})
      :ok
    end

    def connect(config, opts) do
      send(owner(opts), {:transport, :connect, config, opts})
      connect_events(config, opts)
    end

    defp connect_events(%{profile: "refused"}, _opts), do: {:error, "SECRET-CONNECT-SENTINEL"}

    defp connect_events(_config, opts) do
      Enum.each(Keyword.get(opts, :events, []), fn event ->
        send(Keyword.fetch!(opts, :parent_pid), event)
      end)

      {:ok, {:fake_connection, make_ref()}}
    end

    def stop(conn, opts) do
      send(owner(opts), {:transport, :stop, conn})

      case Keyword.get(opts, :stop_result, :ok) do
        :raise -> raise "stop included SECRET-STOP-SENTINEL"
        :throw -> throw("SECRET-STOP-SENTINEL")
        result -> result
      end
    end

    def render_qr(qr, opts) do
      send(owner(opts), {:transport, :render_qr, qr})

      case Keyword.get(opts, :render_result, {:ok, "rendered QR"}) do
        :raise -> raise "renderer included SECRET-QR-SENTINEL"
        result -> result
      end
    end

    def resolve_conn(_opts), do: {:error, :not_used}
    def send_text(_conn, _jid, _text, _opts), do: {:error, :not_used}
    def send_media(_conn, _jid, _media_type, _data, _opts), do: {:error, :not_used}
    def download_media(_media), do: {:error, :not_used}
    def send_reaction(_conn, _message_ref, _emoji), do: {:error, :not_used}
    def send_edit(_conn, _message_ref, _text), do: {:error, :not_used}
    def send_revoke(_conn, _message_ref), do: {:error, :not_used}
    def send_chatstate(_conn, _jid, _state), do: {:error, :not_used}
    def request_pairing_code(_conn, _phone, _opts), do: {:error, :not_used}

    defp owner(opts), do: Keyword.fetch!(opts, :test_pid)
  end

  test "the Amarula transport starts or reuses the shared supervisor" do
    if supervisor = Process.whereis(Amarula.Supervisor) do
      Supervisor.stop(supervisor)
    end

    assert :ok = AmarulaClient.ensure_started([])
    supervisor = Process.whereis(Amarula.Supervisor)
    assert is_pid(supervisor)

    assert :ok = AmarulaClient.ensure_started([])
    assert Process.whereis(Amarula.Supervisor) == supervisor
    assert :ok = Supervisor.stop(supervisor)
  end

  test "pairing starts the transport before connect and cleans up on timeout" do
    assert :timeout =
             Pairing.run("new-string-profile",
               transport: FakeTransport,
               transport_opts: [test_pid: self()],
               timeout: 0
             )

    assert_receive {:transport, :ensure_started}

    assert_receive {:transport, :connect, %{profile: "new-string-profile"}, connect_opts}
    assert connect_opts[:parent_pid] == self()

    assert_receive {:transport, :stop, {:fake_connection, _ref}}
  end

  test "pairing redacts a QR renderer exception and cleans up on task exit" do
    qr = "SECRET-QR-SENTINEL"

    log =
      capture_log(fn ->
        assert :ok =
                 Pairing.run("renderer-failure",
                   transport: FakeTransport,
                   transport_opts: [
                     test_pid: self(),
                     render_result: :raise,
                     success_delay_ms: 0,
                     events: [
                       {:amarula, :connection_update, %{qr: qr}},
                       {:amarula, :connection_update, %{connection: :open}}
                     ]
                   ],
                   timeout: 1
                 )
      end)

    assert_receive {:transport, :stop, {:fake_connection, _ref}}
    assert log =~ "QR content was redacted"
    refute log =~ qr
  end

  test "a QR renderer failure does not log the QR or renderer error data" do
    sentinel = "SECRET-QR-SENTINEL"

    log =
      capture_log(fn ->
        assert :ok =
                 Pairing.render_qr(sentinel, FakeTransport,
                   test_pid: self(),
                   render_result: {:error, sentinel}
                 )
      end)

    assert_receive {:transport, :render_qr, ^sentinel}
    assert log =~ "QR content was redacted"
    refute log =~ sentinel
  end

  test "pairing reports a failed connection without its error data" do
    log =
      capture_log(fn ->
        assert {:error, :connection_failed} =
                 Pairing.run("refused", transport: FakeTransport, transport_opts: [test_pid: self()], timeout: 1)
      end)

    assert log =~ "Error data was redacted"
    refute log =~ "SECRET-CONNECT-SENTINEL"
    refute_received {:transport, :stop, _}
  end

  test "pairing renders QR codes and ignores other events until the connection opens" do
    io =
      ExUnit.CaptureIO.capture_io(fn ->
        log =
          capture_log(fn ->
            assert :ok =
                     Pairing.run("linked",
                       transport: FakeTransport,
                       transport_opts: [
                         test_pid: self(),
                         success_delay_ms: 0,
                         events: [
                           {:amarula, :connection_update, %{qr: "QR-1"}},
                           {:amarula, :pairing_code, %{code: "SECRET-CODE-SENTINEL"}},
                           {:amarula, :pairing_success, %{jid: "SECRET-JID-SENTINEL"}},
                           {:amarula, :error, {:stream_error, "SECRET-ERROR-SENTINEL"}},
                           {:amarula, :presence, %{}},
                           {:amarula, :connection_update, %{connection: :open}}
                         ]
                       ],
                       timeout: 1
                     )
          end)

        assert log =~ "Phone pairing is disabled"
        assert log =~ "Pairing succeeded"
        assert log =~ "WhatsApp profile linked"
        refute log =~ "SENTINEL"
      end)

    assert io =~ "rendered QR"
    assert_received {:transport, :render_qr, "QR-1"}
    assert_received {:transport, :stop, {:fake_connection, _ref}}
  end

  test "pairing cleanup failures are logged without their error data" do
    for stop_result <- [{:error, "SECRET-STOP-SENTINEL"}, :raise, :throw] do
      log =
        capture_log(fn ->
          assert :timeout =
                   Pairing.run("cleanup",
                     transport: FakeTransport,
                     transport_opts: [test_pid: self(), stop_result: stop_result],
                     timeout: 0
                   )
        end)

      assert log =~ "Could not stop the pairing connection"
      refute log =~ "SENTINEL"
    end
  end

  test "the Mix task requires exactly one profile" do
    assert_raise Mix.Error, ~r/usage: mix jido_chat_whatsapp.pair PROFILE/, fn ->
      Mix.Tasks.JidoChatWhatsapp.Pair.run([])
    end
  end

  test "the Mix task rejects phone pairing without exposing the phone value" do
    phone = "15551234567"

    error =
      assert_raise Mix.Error, fn ->
        Mix.Tasks.JidoChatWhatsapp.Pair.run(["safe-profile", "--phone", phone])
      end

    assert Exception.message(error) =~ "QR-only"
    refute Exception.message(error) =~ phone
  end
end
