defmodule Jido.Chat.WhatsApp.MixProject do
  use Mix.Project

  @version "0.1.0"
  @jido_chat_ref "7652b6d74c4fc8170149ae1cfd08f981cfb1ea27"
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
        plt_add_apps: [:mix]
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
      extra_applications: [:logger]
    ]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  defp chat_dependency do
    {:jido_chat, github: "agentjido/jido_chat", ref: @jido_chat_ref}
  end

  defp deps do
    [
      chat_dependency(),
      {:mdex, "~> 0.15.0", override: true},
      {:amarula, "~> 0.5.0"},
      {:protobuf, "~> 0.17.0"},
      {:zoi, "~> 0.19.0"},
      {:dotenvy, "~> 1.2"},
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
        "CONTRIBUTING.md"
      ],
      groups_for_modules: [
        Adapter: [
          Jido.Chat.WhatsApp,
          Jido.Chat.WhatsApp.Adapter,
          Jido.Chat.WhatsApp.Source,
          Jido.Chat.WhatsApp.Message
        ],
        Transport: [
          Jido.Chat.WhatsApp.Transport,
          Jido.Chat.WhatsApp.Transport.AmarulaClient
        ],
        "Mix Tasks": [
          Mix.Tasks.JidoChatWhatsapp.Pair
        ]
      ]
    ]
  end
end
