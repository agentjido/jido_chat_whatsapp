# Plumbline requires Elixir 1.20. Older test lanes do not load it, so these
# contracts compile to nothing there and run only where Plumbline is available.
unless Code.ensure_loaded?(Plumbline.APICase) do
  defmodule Plumbline.APICase do
    @moduledoc false
    defmacro __using__(_opts), do: quote(do: import(Plumbline.APICase))
    defmacro public_api(_module, _block), do: nil
    defmacro internal(_module), do: nil
  end
end

defmodule Jido.Chat.WhatsApp.PublicAPITest do
  use Plumbline.APICase, async: true

  public_api Jido.Chat.WhatsApp do
    @spec adapter() :: module()
    @spec event_definitions() :: [module()]
  end

  public_api Jido.Chat.WhatsApp.Adapter do
  end

  public_api Jido.Chat.WhatsApp.Source do
    @spec emit(Jido.Chat.Client.t(), GenServer.server(), term()) :: :ok | {:error, term()}
  end

  public_api Jido.Chat.WhatsApp.Message do
    @function to_payload: 1
    @spec address_to_jid(term()) :: String.t() | nil
    @spec incoming_attrs(Amarula.Msg.t() | map()) :: {:ok, map()} | {:error, term()}
    @spec reaction_event(map()) :: {:ok, map()} | {:error, term()}
    @spec thread_id(String.t() | nil) :: String.t() | nil
    @spec to_payload(Amarula.Msg.t(), map()) :: map()
  end

  public_api Jido.Chat.WhatsApp.Transport do
    @callback connect(config :: map(), opts :: keyword()) :: {:ok, conn()} | {:error, term()}
    @callback download_media(Amarula.Content.Media.t()) :: {:ok, binary()} | {:error, term()}
    @callback ensure_started(opts :: keyword()) :: :ok | {:error, term()}
    @callback render_qr(qr :: String.t(), opts :: keyword()) :: {:ok, String.t()} | {:error, term()}
    @callback request_pairing_code(conn(), phone :: String.t(), opts :: keyword()) ::
                {:ok, String.t()} | {:error, term()}
    @callback resolve_conn(opts :: keyword()) :: {:ok, conn()} | {:error, term()}
    @callback send_chatstate(conn(), jid :: String.t(), state :: :composing | :recording | :paused) ::
                :ok | {:error, term()}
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
    @callback send_text(conn(), jid :: String.t(), text :: String.t(), opts :: keyword()) ::
                send_result()
    @callback stop(conn(), opts :: keyword()) :: :ok | {:error, term()}
    @optional_callbacks ensure_started: 1
    @optional_callbacks render_qr: 2
    @optional_callbacks stop: 2
    @type conn() :: GenServer.server()
    @type message_ref() :: {String.t(), String.t(), boolean()}
    @type send_result() :: {:ok, String.t()} | {:error, term()}
  end

  public_api Jido.Chat.WhatsApp.Transport.AmarulaClient do
  end

  public_api Mix.Tasks.JidoChatWhatsapp.Pair do
  end
end
