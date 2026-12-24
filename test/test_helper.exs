# Coverage instrumentation slows message passing; wait longer before failing.
ExUnit.start(exclude: [:live], assert_receive_timeout: 1_000)

for env_file <- [".env", ".env.test"], File.exists?(env_file) do
  Dotenvy.source!(env_file)
end

# Load test doubles only for ExUnit; they are not application modules.
for fixture <- Path.wildcard(Path.join(__DIR__, "support/fixtures/*.exs")) do
  Code.require_file(fixture)
end
