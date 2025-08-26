defmodule JobFinder.MixProject do
  use Mix.Project

  def project do
    [
      app: :job_finder,
      version: "0.1.0",
      elixir: "~> 1.18",
      start_permanent: Mix.env() == :prod,
      deps: deps()
    ]
  end

  # Run "mix help compile.app" to learn about applications.
  def application do
    [
      extra_applications: [:logger]
    ]
  end

  # Run "mix help deps" to learn about dependencies.
  defp deps do
    [
      # Your libraries
      {:venom, git: "git@github.com:vectorfrog/venom.git"},
      {:oracle, git: "git@github.com:vectorfrog/oracle.git"}
    ]
  end
end
