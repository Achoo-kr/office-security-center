defmodule OfficeSecurityCenter.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      OfficeSecurityCenterWeb.Telemetry,
      {DNSCluster,
       query: Application.get_env(:office_security_center, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: OfficeSecurityCenter.PubSub},
      # Start a worker by calling: OfficeSecurityCenter.Worker.start_link(arg)
      # {OfficeSecurityCenter.Worker, arg},
      # Start to serve requests, typically the last entry
      OfficeSecurityCenterWeb.Endpoint
    ]

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: OfficeSecurityCenter.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    OfficeSecurityCenterWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
