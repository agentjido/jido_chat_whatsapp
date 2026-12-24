# Plumbline requires Elixir 1.20. Older test lanes do not load it, so these
# contracts compile to nothing there and run only where Plumbline is available.
unless Code.ensure_loaded?(Plumbline.APICase) do
  defmodule Plumbline.APICase do
    @moduledoc false
    defmacro __using__(_opts), do: quote(do: import(Plumbline.APICase))
    defmacro public_api(_module, _block), do: nil
  end
end

defmodule Jido.Chat.WhatsApp.PublicAPITest do
  use Plumbline.APICase, async: true

  public_api Jido.Chat.WhatsApp do
    @spec adapter() :: module()
    @spec authenticate(map(), term(), keyword()) :: term()
    @spec cleanup_connection(
            term(),
            keyword()
          ) :: :ok | {:error, atom()}
    @spec source() :: module()
  end

  public_api Jido.Chat.WhatsApp.AccountIdentity do
    @spec normalize(term()) :: {:ok, t()} | {:error, :unavailable}
    @type t() :: %{
            phone_number: String.t() | nil,
            display_name: String.t() | nil,
            account_jids: [String.t()]
          }
  end

  public_api Jido.Chat.WhatsApp.Adapter do
  end

  public_api Jido.Chat.WhatsApp.Application do
  end

  public_api Jido.Chat.WhatsApp.Connection do
    @spec cleanup(
            term(),
            keyword()
          ) :: :ok | {:error, atom()}
    @spec options(
            term(),
            keyword()
          ) :: map() | {:error, term()}
  end

  public_api Jido.Chat.WhatsApp.ConnectionWorker do
    @spec logout(GenServer.server()) :: :ok | {:error, term()}
    @spec reconnect(GenServer.server()) :: :ok | {:error, term()}
    @spec refresh_identity(GenServer.server()) :: :ok | {:error, :not_connected}
    @spec start_link({Jido.Chat.Client.t(), pid(), keyword()} | keyword()) :: GenServer.on_start()
    @spec status(GenServer.server()) :: map()
    @type callback_mfa() :: {module(), atom(), [term()]}
  end

  public_api Jido.Chat.WhatsApp.Message do
    @function to_payload: 1
    @spec address_to_jid(term()) :: String.t() | nil
    @spec identity_jid(term()) :: String.t() | nil
    @spec incoming_attrs(Amarula.Msg.t() | map()) :: {:ok, map()} | {:error, term()}
    @spec normalize_jids(term()) :: [String.t()]
    @spec reaction_event(map()) :: {:ok, map()} | {:error, term()}
    @spec thread_id(String.t() | nil) :: String.t() | nil
    @spec thread_id(String.t(), String.t() | nil) :: String.t()
    @spec to_payload(Amarula.Msg.t(), map()) :: map()
  end

  public_api Jido.Chat.WhatsApp.MessageFormatter do
    @spec normalize_format(term()) :: :markdown | :plain_text
    @spec render(String.t() | nil, term()) :: String.t() | nil
  end

  public_api Jido.Chat.WhatsApp.Pairing.Request do
    @struct context: :required, id: :optional, request: :required, version: :optional
    @spec call(tuple(), term(), map()) :: term()
    @type t() :: %Jido.Chat.WhatsApp.Pairing.Request{
            context: term(),
            id: reference() | nil,
            request: map(),
            version: 1
          }
  end

  public_api Jido.Chat.WhatsApp.PairingSession do
    @function child_spec: 1
    @spec authenticate(map(), term(), keyword()) :: term()
    @spec discard_signals(
            [Jido.Signal.t()],
            keyword()
          ) :: :ok
    @spec start_link(keyword()) :: GenServer.on_start()
  end

  public_api Jido.Chat.WhatsApp.SendOptions do
    @struct action: :optional,
            caption: :optional,
            conn: :optional,
            connection: :optional,
            file_name: :optional,
            filename: :optional,
            format: :optional,
            mentions: :optional,
            profile: :optional,
            ptt: :optional,
            ptv: :optional,
            quoted: :optional,
            seconds: :optional,
            status: :optional,
            title: :optional,
            transport: :optional,
            view_once: :optional
    @function new: 1
    @function schema: 0
    @spec conn_opts(t()) :: keyword()
    @spec media_transport_opts(t()) :: keyword()
    @spec text_transport_opts(t()) :: keyword()
    @type t() :: %Jido.Chat.WhatsApp.SendOptions{
            action: nil | nil | any(),
            caption: nil | nil | binary(),
            conn: nil | nil | any(),
            connection: nil | nil | any(),
            file_name: nil | nil | binary(),
            filename: nil | nil | binary(),
            format: :markdown | :plain_text,
            mentions: nil | nil | any(),
            profile: nil | nil | any(),
            ptt: nil | nil | boolean(),
            ptv: nil | nil | boolean(),
            quoted: nil | nil | any(),
            seconds: nil | nil | integer(),
            status: nil | nil | any(),
            title: nil | nil | binary(),
            transport: any(),
            view_once: nil | nil | boolean()
          }
  end

  public_api Jido.Chat.WhatsApp.Source do
  end

  public_api Jido.Chat.WhatsApp.Storage.Mnesia do
    @function child_spec: 1
    @spec clear(handle(), term()) :: :ok | {:error, atom()}
    @spec current?(term()) :: boolean()
    @spec delete(handle(), term(), term(), term()) :: :ok | {:error, atom()}
    @spec get(handle(), term(), term(), term()) :: {:ok, term()} | :error | {:error, atom()}
    @spec list_keys(handle(), term(), term()) :: {:ok, list()} | {:error, atom()}
    @spec list_profiles(handle()) :: {:ok, list()} | {:error, atom()}
    @spec new(keyword()) :: handle()
    @spec put(handle(), term(), term(), term(), term()) :: :ok | {:error, atom()}
    @spec ready() :: {:ok, term()} | {:error, :storage_unavailable}
    @spec seed(handle(), term(), map()) :: :ok | {:error, atom()}
    @spec start_link(keyword()) :: GenServer.on_start()
    @spec unwatch() :: :ok | {:error, :storage_unavailable}
    @spec watch() :: {:ok, {pid(), reference()}} | {:error, :storage_unavailable}
    @type handle() :: %{scope: term(), generation: term()}
  end

  public_api Jido.Chat.WhatsApp.Storage.Request do
    @struct binding: :required, id: :optional, request: :required, version: :optional
    @spec call({module(), atom(), list()}, term(), map()) :: term()
    @type t() :: %Jido.Chat.WhatsApp.Storage.Request{
            binding: term(),
            id: reference() | nil,
            request: map(),
            version: 1
          }
  end

  public_api Jido.Chat.WhatsApp.Storage.Runtime do
    @function child_spec: 1
    @spec start_link(keyword()) :: Supervisor.on_start()
  end

  public_api Jido.Chat.WhatsApp.Storage.Split do
    @spec durable_records(map()) :: map()
    @spec binding_options(
            term(),
            keyword()
          ) :: keyword()
    @spec clear(state(), String.t()) :: :ok | {:error, term()}
    @spec delete(state(), String.t(), term(), term()) :: :ok | {:error, term()}
    @spec durable_records(map(), [String.t()]) :: map()
    @spec encode_records(map()) :: %{required({String.t(), String.t()}) => String.t()}
    @spec get(state(), String.t(), term(), term()) :: {:ok, term()} | :error | {:error, term()}
    @spec list_keys(state(), String.t(), term()) :: {:ok, list()} | {:error, term()}
    @spec list_profiles(state()) :: {:ok, [String.t()]} | {:error, term()}
    @spec new(keyword()) :: state()
    @spec prepare(state()) :: :ok | {:error, atom()}
    @spec profile(term()) :: String.t()
    @spec put(state(), String.t(), term(), term(), term()) :: :ok | {:error, term()}
    @spec seed(state(), map()) :: :ok | {:error, atom()}
    @type state() :: map()
  end

  public_api Jido.Chat.WhatsApp.Storage.Temporary do
    @function child_spec: 1
    @spec clear(pid(), String.t()) :: :ok | {:error, atom()}
    @spec delete(pid(), String.t(), term(), term()) :: :ok | {:error, atom()}
    @spec discard(pid()) :: :ok
    @spec freeze(pid()) :: map()
    @spec get(pid(), String.t(), term(), term()) :: term()
    @spec list_keys(pid(), String.t(), term()) :: {:ok, list()} | {:error, atom()}
    @spec list_profiles(pid()) :: {:ok, [String.t()]}
    @spec new(keyword()) :: pid()
    @spec put(pid(), String.t(), term(), term(), term()) :: :ok | {:error, atom()}
    @spec start_link(keyword()) :: GenServer.on_start()
  end

  public_api Jido.Chat.WhatsApp.Transport do
    @optional_callbacks account_identity: 1
    @optional_callbacks account_jids: 1
    @optional_callbacks canonical_user_id: 2
    @optional_callbacks cleanup: 2
    @optional_callbacks connection_processes: 1
    @optional_callbacks ensure_started: 1
    @optional_callbacks health: 1
    @optional_callbacks logout: 2
    @optional_callbacks media_reference: 2
    @optional_callbacks recovery_status: 1
    @optional_callbacks render_qr: 2
    @optional_callbacks resolve_media_reference: 2
    @optional_callbacks stop: 2
    @optional_callbacks user_phone: 2
    @callback account_identity(conn()) ::
                {:ok, Jido.Chat.WhatsApp.AccountIdentity.t()} | {:error, :unavailable | :timeout}
    @callback account_jids(conn()) :: {:ok, [String.t()]} | {:error, term()}
    @callback canonical_user_id(conn(), String.t()) :: {:ok, String.t()} | {:error, term()}
    @callback cleanup(config :: map(), opts :: keyword()) :: :ok | {:error, atom()}
    @callback connect(config :: map(), opts :: keyword()) :: {:ok, conn()} | {:error, term()}
    @callback connection_processes(conn()) :: {:ok, [pid()]} | {:error, term()}
    @callback download_media(Amarula.Content.Media.t()) :: {:ok, binary()} | {:error, term()}
    @callback ensure_started(opts :: keyword()) :: :ok | {:error, term()}
    @callback health(conn()) :: :ok | {:error, term()}
    @callback logout(
                conn(),
                keyword()
              ) :: :ok | {:error, term()}
    @callback media_reference(conn(), Amarula.Content.Media.t()) :: {:ok, String.t()} | {:error, term()}
    @callback recovery_status(conn()) :: :reconnecting | :failed
    @callback render_qr(qr :: String.t(), opts :: keyword()) :: {:ok, String.t()} | {:error, term()}
    @callback request_pairing_code(conn(), phone :: String.t(), opts :: keyword()) ::
                {:ok, String.t()} | {:error, term()}
    @callback resolve_conn(opts :: keyword()) :: {:ok, conn()} | {:error, term()}
    @callback resolve_media_reference(conn(), String.t()) :: {:ok, Amarula.Content.Media.t()} | {:error, term()}
    @callback send_chatstate(
                conn(),
                jid :: String.t(),
                state :: :composing | :recording | :paused
              ) :: :ok | {:error, term()}
    @callback send_edit(conn(), message_ref(), text :: String.t()) :: send_result()
    @callback send_media(
                conn(),
                jid :: String.t(),
                media_type :: :image | :video | :audio | :document | :sticker,
                data :: binary(),
                opts :: keyword()
              ) :: send_result()
    @callback send_reaction(conn(), message_ref(), emoji :: String.t()) :: send_result()
    @callback send_revoke(conn(), message_ref()) :: send_result()
    @callback send_text(conn(), jid :: String.t(), text :: String.t(), opts :: keyword()) :: send_result()
    @callback stop(conn(), opts :: keyword()) :: :ok | {:error, term()}
    @callback user_phone(conn(), String.t()) :: {:ok, String.t() | nil} | {:error, term()}
    @type conn() :: GenServer.server()
    @type message_ref() :: {String.t(), String.t(), boolean()}
    @type send_result() :: {:ok, String.t()} | {:error, term()}
  end

  public_api Jido.Chat.WhatsApp.Transport.AmarulaClient do
    @spec cleanup(
            map(),
            keyword()
          ) :: :ok | {:error, atom()}
  end

  public_api Jido.Chat.WhatsApp.Transport.AmarulaRuntime do
    @function child_spec: 1
    @spec ready() :: {:ok, pid()} | {:error, :runtime_unavailable}
    @spec start_link(keyword()) :: Supervisor.on_start()
  end

  public_api Jido.Chat.WhatsApp.Transport.RuntimeHealth do
    @function child_spec: 1
    @spec start_link(keyword()) :: GenServer.on_start()
  end

  public_api Mix.Tasks.JidoChatWhatsapp.Pair do
  end
end
