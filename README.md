# Jido Chat WhatsApp

[![Hex.pm](https://img.shields.io/hexpm/v/jido_chat_whatsapp.svg)](https://hex.pm/packages/jido_chat_whatsapp)
[![Hex Docs](https://img.shields.io/badge/hex-docs-lightgreen.svg)](https://hexdocs.pm/jido_chat_whatsapp/)
[![CI](https://github.com/agentjido/jido_chat_whatsapp/actions/workflows/ci.yml/badge.svg)](https://github.com/agentjido/jido_chat_whatsapp/actions/workflows/ci.yml)
[![License](https://img.shields.io/hexpm/l/jido_chat_whatsapp.svg)](https://github.com/agentjido/jido_chat_whatsapp/blob/main/LICENSE)
[![Website](https://img.shields.io/badge/website-jido.run-0f172a.svg)](https://jido.run)
[![Ecosystem](https://img.shields.io/badge/ecosystem-jido.run-0ea5e9.svg)](https://jido.run/ecosystem)
[![Discord](https://img.shields.io/badge/discord-join-5865F2.svg?logo=discord&logoColor=white)](https://jido.run/discord)

`jido_chat_whatsapp` provides the `Jido.Chat.WhatsApp.Adapter` adapter for the public Chat Signal contract.

## Release status

This branch builds on a pinned Jido Chat v3 Git revision. Hex publication waits
for a Jido Chat v3 release on Hex. Until then, depend on this repository by Git
commit:

```elixir
{:jido_chat_whatsapp, github: "agentjido/jido_chat_whatsapp", ref: "COMMIT"}
```

## Link a device

The adapter acts as a WhatsApp linked device through Amarula. Link an Amarula
profile once by scanning a QR code in the terminal:

```sh
mix jido_chat_whatsapp.pair sales --timeout 180
```

Amarula keeps the profile's credentials in its own storage. Keep QR data,
pairing codes, profile storage and credentials out of logs, Signals and source
control. Phone-code pairing is disabled.

## Send messages

Build an explicit client for one linked profile and call the `Jido.Chat`
functions. A room ID is a WhatsApp JID, such as `15551234567@s.whatsapp.net`
or `120363000000000000@g.us`. A bare phone number is treated as a user JID.

```elixir
client = Jido.Chat.Client.new!(Jido.Chat.WhatsApp.Adapter, id: "sales", config: [profile: "sales"])

case Jido.Chat.send_text(client, "15551234567@s.whatsapp.net", "Hello") do
  {:ok, completed} -> completed.data["result"]["id"]
  {:error, %Jido.Chat.Error{code: code}} -> {:error, code}
  {:error, %Jido.Chat.Errors.Contract{code: code}} -> {:error, code}
end
```

Each call returns a completion Signal or an error. A `Jido.Chat.Error` carries
a failure Signal whose `outcome` says whether WhatsApp may have received the
request: `not_attempted` when no connection was running or the request was
invalid, and `unknown` when the send itself failed. A
`Jido.Chat.Errors.Contract` rejects invalid arguments before any work. The client's
transport resolves the running connection for the profile, so start the
inbound Source below (or another Amarula connection for the profile) first.

`Jido.Chat.WhatsApp.Transport.AmarulaClient` is the default transport. Pass
`transport: MyTransport` to `Jido.Chat.Client.new!/2` to use another
implementation of `Jido.Chat.WhatsApp.Transport`, such as a test double.

## Receive messages

`Jido.Chat.WhatsApp.Source` is a push source for the shared
`Jido.Chat.Sensor`. The Sensor starts one linked-device connection for the
client's profile and stops it when the Sensor stops. Supervise the Sensor in
your application:

```elixir
{:ok, sensor} =
  Jido.Chat.Sensor.start_link(
    client: client,
    source: Jido.Chat.WhatsApp.Source,
    emit: "jido.chat.**",
    dispatch: {:pid, target: self()}
  )
```

`Jido.Chat.WhatsApp.event_definitions/0` lists the facts it emits:
`MessageReceived`, `ReactionAdded`, `ReactionRemoved` and
`NormalizationFailed`. An item the adapter cannot map becomes a
`NormalizationFailed` fact in the same delivery.

## Operation support

Native: `send_message`, `send_file`, `edit_message`, `delete_message`,
`start_typing`, `fetch_metadata`, `add_reaction`, `remove_reaction` and
`open_dm`. `Jido.Chat.capabilities/1` reports every other operation as
unsupported, and calling one returns an `:unsupported` error without contacting
WhatsApp. Media in received messages is described by an opaque resource
reference; this branch does not download it.

## Checks

Run `mix test`, `mix quality`, `mix coveralls` and `mix plumbline`. Live tests stay excluded by
default and need `RUN_LIVE_WHATSAPP_TESTS=true`, `WHATSAPP_PROFILE` and
`WHATSAPP_TEST_JID`. Run `mix docs` to build the API documentation.
