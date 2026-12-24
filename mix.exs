defmodule Jido.Chat.WhatsApp.MixProject do
  use Mix.Project

  @version "0.1.0"
  # Jido Chat V3 before 257bb1b, the last core revision without consolidated adapters.
  @jido_chat_ref "c0e1cf36e3ae3ca205427f8aa992951458915425"
  @source_url "https://github.com/agentjido/jido_chat_whatsapp"
  @description "WhatsApp linked-device adapter package for Jido.Chat"

  def project do
    [
      app: :jido_chat_whatsapp,
      version: @version,
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      aliases: aliases(),
      name: "Jido Chat WhatsApp",
      description: @description,
      source_url: @source_url,
      homepage_url: @source_url,
      package: package(),
      docs: docs(),
      test_coverage: [
        tool: ExCoveralls,
        summary: [threshold: 80],
        export: "cov"
      ],
      dialyzer: [
        plt_local_path: "priv/plts/project.plt",
        plt_core_path: "priv/plts/core.plt",
        plt_add_apps: [:mix, :ex_unit]
      ]
    ]
  end

  def cli do
    [
      preferred_envs: [
        quality: :test,
        q: :test,
        cover: :test,
        coveralls: :test,
        "coveralls.github": :test,
        "coveralls.html": :test
      ]
    ]
  end

  def application do
    [
      mod: {Jido.Chat.WhatsApp.Application, []},
      extra_applications: [:logger, :mnesia]
    ]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  defp deps do
    [
      {:mdex, "~> 0.15.0", override: true},
      chat_dependency(),
      {:amarula, "~> 0.6.0"},
      {:earmark_parser, "~> 1.4.46"},
      {:protobuf, "~> 0.17.0", override: true},
      {:dotenvy, "~> 1.2"},
      {:stream_data, "~> 1.1", only: :test},
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:dialyxir, "~> 1.4", only: [:dev, :test], runtime: false},
      {:doctor, "~> 0.21", only: [:dev, :test], runtime: false},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false},
      {:excoveralls, "~> 0.18", only: [:dev, :test]},
      {:git_hooks, "~> 0.8", only: [:dev, :test], runtime: false},
      {:git_ops, "~> 2.9", only: :dev, runtime: false},
      {:plumbline, "1.0.0-rc.1", only: plumbline_envs(), runtime: false}
    ]
  end

  # Set JIDO_CHAT_PATH to develop against a local Jido Chat checkout.
  defp chat_dependency do
    case {Mix.env(), System.get_env("JIDO_CHAT_PATH")} do
      {env, path} when env in [:dev, :test] and is_binary(path) and path != "" ->
        {:jido_chat, path: Path.expand(path, __DIR__), override: true}

      {env, _path} when env in [:dev, :test] ->
        {:jido_chat, github: "agentjido/jido_chat", ref: @jido_chat_ref, override: true}

      _ ->
        {:jido_chat, "~> 3.0.0-dev"}
    end
  end

  # Plumbline requires Elixir 1.20. Keep the dependency in the lock on older versions.
  defp plumbline_envs do
    if Version.match?(System.version(), "~> 1.20"), do: [:dev, :test], else: []
  end

  defp aliases do
    [
      setup: ["deps.get"],
      install_hooks: ["git_hooks.install"],
      q: ["quality"],
      cover: ["coveralls"],
      quality: [
        "format --check-formatted",
        "compile --warnings-as-errors",
        "credo --min-priority higher",
        "dialyzer",
        "doctor --raise"
      ]
    ]
  end

  defp package do
    [
      files: ["lib", "mix.exs", "README.md", "LICENSE", "CHANGELOG.md", "usage-rules.md", "docs"],
      maintainers: ["Mike Hostetler"],
      licenses: ["Apache-2.0"],
      links: %{
        "Changelog" => "https://hexdocs.pm/jido_chat_whatsapp/changelog.html",
        "Discord" => "https://jido.run/discord",
        "Documentation" => "https://hexdocs.pm/jido_chat_whatsapp",
        "GitHub" => @source_url,
        "Website" => "https://jido.run"
      }
    ]
  end

  defp docs do
    [
      main: "readme",
      source_ref: "v#{@version}",
      source_url: @source_url,
      extras: [
        "README.md",
        "CHANGELOG.md",
        "docs/whatsapp_adapter_plan.md",
        "docs/preview_validation.md",
        "docs/adapter_contracts.md",
        "CONTRIBUTING.md"
      ],
      groups_for_modules: [
        Adapter: [
          Jido.Chat.WhatsApp,
          Jido.Chat.WhatsApp.Adapter,
          Jido.Chat.WhatsApp.Source,
          Jido.Chat.WhatsApp.Message,
          Jido.Chat.WhatsApp.MessageFormatter,
          Jido.Chat.WhatsApp.SendOptions,
          Jido.Chat.WhatsApp.AccountIdentity
        ],
        "Linked Device": [
          Jido.Chat.WhatsApp.Connection,
          Jido.Chat.WhatsApp.ConnectionWorker,
          Jido.Chat.WhatsApp.PairingSession,
          Jido.Chat.WhatsApp.Pairing.Request,
          Jido.Chat.WhatsApp.Application
        ],
        Storage: [~r/^Jido\.Chat\.WhatsApp\.Storage\./],
        Transport: [~r/^Jido\.Chat\.WhatsApp\.Transport/],
        "Mix Tasks": [Mix.Tasks.JidoChatWhatsapp.Pair]
      ]
    ]
  end
end
