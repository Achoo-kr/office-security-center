defmodule OfficeSecurityCenterWeb.WallLiveTest do
  use OfficeSecurityCenterWeb.ConnCase

  import Phoenix.LiveViewTest

  test "GET / renders the fixed outside-inside dashboard", %{conn: conn} do
    {:ok, _view, html} = live(conn, ~p"/")

    assert html =~ "회사 보안 현황: 안과 밖"
    assert html =~ "Office Sense"
    assert html =~ "Outside"
    assert html =~ "밖에서 보이는 우리"
    assert html =~ "Inside"
    assert html =~ "우리의 내부 자산들"
    assert html =~ "외부 평판"
    assert html =~ "긍정 3 / 부정 0"
    assert html =~ "Jobplanet"
    assert html =~ ~s(/images/office-sense-mark.png)
    assert html =~ "보안 운영 데이터 기준일: 2026-07-09"
    assert html =~ ~s(phx-click="dashboard_action")
    refute html =~ "뉴스 평판"
    refute html =~ "채용 평판"
    refute html =~ "한눈" <> "보안"
    refute html =~ "프로토타입" <> " v0.2"
    refute html =~ "시연" <> " 데이터"
    refute html =~ "이 동작은 아직 연결되지 않았습니다"
    refute html =~ "fixed-view-label"
    refute html =~ ~s(id="scenario")
    refute html =~ "밖에서 본 회사"
    refute html =~ "세상이 우리를 보는 눈"
    refute html =~ "안에서 지키는 회사"
    refute html =~ "우리가 지키고 있는 것"
    refute html =~ "안 2 아침 브리핑"
    refute html =~ "안 6 리스크 지도"
  end

  test "dashboard actions are handled by the LiveView", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")

    assert view
           |> element(".crosszone button", "계정 잠금 지시")
           |> render_click() =~ "퇴사자 계정 잠금 요청을 접수했습니다."
  end
end
