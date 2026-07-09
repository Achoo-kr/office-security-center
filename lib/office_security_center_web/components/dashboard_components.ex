defmodule OfficeSecurityCenterWeb.DashboardComponents do
  @moduledoc """
  Function components for the Office Sense dashboard.

  These components keep repeated presentation details out of the page LiveView
  while leaving screen-level state and routing in the LiveView itself.
  """

  use OfficeSecurityCenterWeb, :html

  attr :snapshot, :map, required: true

  def dashboard_topbar(assigns) do
    ~H"""
    <header class="topbar">
      <div class="wrap topbar-in">
        <div class="brand">
          <img class="mark" src={~p"/images/office-sense-mark.png"} alt="" width="26" height="26" />
          {@snapshot.brand.name} <small>{@snapshot.brand.subtitle}</small>
        </div>
        <div class="topdate mono">{@snapshot.as_of}</div>
      </div>
    </header>
    """
  end

  attr :snapshot, :map, required: true

  def brief_head(assigns) do
    ~H"""
    <div class="brief-head">
      <div>
        <h2 class="v-title">{@snapshot.title}</h2>
        <p class="v-sub">{@snapshot.subtitle}</p>
      </div>
      <div class="headchips">
        <span :for={chip <- @snapshot.chips} class={["chip", chip.kind]}>{chip.text}</span>
      </div>
    </div>
    """
  end

  attr :column, :map, required: true

  def column_head(assigns) do
    ~H"""
    <div class={["colhead", @column.heading_class]}>
      <h3>{@column.title}</h3>
      <p>{@column.subtitle}</p>
    </div>
    """
  end

  attr :signal, :map, required: true

  def signal_card(assigns) do
    assigns = assign_detail_sections(assigns)

    ~H"""
    <div class={[
      "card ovi-card",
      @signal.grid_class,
      @signal[:hot] && "hot",
      @signal[:link_no] && "linked"
    ]}>
      <div class="ovi-top">
        <span class={["dot", @signal.dot]}></span>
        <span class="ovi-name">{@signal.name}</span>
        <span class={["chip", @signal.chip.kind]}>{@signal.chip.text}</span>
        <span :if={@signal[:link_no]} class="linkno">{@signal.link_no}</span>
      </div>

      <.value_fragments :if={@signal[:value_fragments]} signal={@signal} />

      <div :if={@signal[:bandbar?]} class="bandbar">
        <span class="band"></span><span class="tick"></span>
      </div>

      <.event_chain :if={@signal[:chain]} chain={@signal.chain} />
      <.mini_stats :if={@signal[:ministats]} stats={@signal.ministats} />

      <.detail :for={detail <- @details_before_media} detail={detail} />

      <svg
        :if={@signal[:sparkline_points]}
        class="yearspark"
        viewBox="0 0 240 26"
        preserveAspectRatio="none"
        aria-hidden="true"
      >
        <polyline points={@signal.sparkline_points} />
      </svg>

      <.detail :for={detail <- @details_after_media} detail={detail} />

      <.actions :if={@signal[:actions]} actions={@signal.actions} />
      <.prescription :if={@signal[:prescription]} prescription={@signal.prescription} />
    </div>
    """
  end

  attr :signal, :map, required: true

  def value_fragments(assigns) do
    ~H"""
    <div class={["big", @signal[:value_class]]}>
      <.fragments fragments={@signal.value_fragments} />
    </div>
    """
  end

  attr :detail, :map, required: true

  def detail(assigns) do
    ~H"""
    <div class="ovi-sub">
      <.fragments fragments={@detail.fragments} />
      <span :if={@detail[:tag]} class={["tag", @detail.tag.kind]}>{@detail.tag.text}</span>
    </div>
    """
  end

  attr :fragments, :list, required: true

  def fragments(assigns) do
    ~H"""
    <span :for={fragment <- @fragments} class={fragment[:class]}>{fragment.text}</span>
    """
  end

  attr :chain, :list, required: true

  def event_chain(assigns) do
    ~H"""
    <div class="chain mini">
      <%= for {node, index} <- Enum.with_index(@chain) do %>
        <span :if={index > 0} class="arr">-&gt;</span>
        <span class={["node", node.class]}>{node.label}<small>{node.small}</small></span>
      <% end %>
    </div>
    """
  end

  attr :stats, :list, required: true

  def mini_stats(assigns) do
    ~H"""
    <div class="ministats">
      <span :for={stat <- @stats} class="ms">
        <span class="k">{stat.label}</span><span class={["v mono", stat[:value_class]]}>{stat.value}</span>
      </span>
    </div>
    """
  end

  attr :actions, :list, required: true

  def actions(assigns) do
    ~H"""
    <div class="ovi-actions">
      <button
        :for={action <- @actions}
        type="button"
        class={button_class(action)}
        phx-click="dashboard_action"
        phx-value-action={action.id}
      >
        {action.label}
      </button>
    </div>
    """
  end

  attr :prescription, :map, required: true

  def prescription(assigns) do
    ~H"""
    <div class="rx">
      <span>{@prescription.text}</span>
      <button
        type="button"
        class={button_class(@prescription.action)}
        phx-click="dashboard_action"
        phx-value-action={@prescription.action.id}
      >
        {@prescription.action.label}
      </button>
    </div>
    """
  end

  attr :segment, :map, required: true

  def wall_segment(assigns) do
    ~H"""
    <div class={["wallseg", @segment.class]} aria-hidden="true">
      <div :if={@segment[:connector?]} class="connectorwrap">
        <svg viewBox="0 0 64 34" preserveAspectRatio="none">
          <polyline points="0,17 22,17 32,7 42,17 64,17" />
          <circle cx="32" cy="7" r="3.2" />
        </svg>
        <span class="linkno">{@segment.link_no}</span>
      </div>
    </div>
    """
  end

  attr :cross_wall, :map, required: true

  def cross_zone(assigns) do
    ~H"""
    <div class="card crosszone">
      <div class="cz-label">벽을 넘은 신호 <span class="count">{@cross_wall.count}</span></div>
      <div class="cz-item">
        <span class="linkno">{@cross_wall.link_no}</span>
        <div class="cz-body">
          <div class="cz-title">{@cross_wall.title}</div>
          <div class="cz-sub">{@cross_wall.description}</div>
        </div>
        <button
          type="button"
          class={button_class(@cross_wall.action)}
          phx-click="dashboard_action"
          phx-value-action={@cross_wall.action.id}
        >
          {@cross_wall.action.label}
        </button>
      </div>
      <div class="cz-empty">{@cross_wall.empty}</div>
    </div>
    """
  end

  attr :snapshot, :map, required: true

  def dashboard_footer(assigns) do
    ~H"""
    <footer class="foot">
      <div class="wrap">{@snapshot.footer}</div>
    </footer>
    """
  end

  defp assign_detail_sections(assigns) do
    details = assigns.signal[:details] || []

    if assigns.signal[:sparkline_points] do
      assigns
      |> assign(:details_before_media, Enum.take(details, 1))
      |> assign(:details_after_media, Enum.drop(details, 1))
    else
      assigns
      |> assign(:details_before_media, details)
      |> assign(:details_after_media, [])
    end
  end

  defp button_class(action) do
    styles = action[:style] || []
    style_classes = styles |> List.wrap() |> Enum.map(&button_style_class/1)

    ["btn" | style_classes]
  end

  defp button_style_class(:primary), do: "primary"
  defp button_style_class(:lock), do: "lockbtn"
  defp button_style_class(:small), do: "sm"
  defp button_style_class(_unknown), do: nil
end
