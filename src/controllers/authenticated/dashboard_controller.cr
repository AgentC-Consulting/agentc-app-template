require "../../views/components/pages/dashboard_component"
require "../../views/components/layouts/application_layout"

class Authenticated::DashboardController < Authenticated::BaseAuthenticatedController
  def profile : Nil
    user = current_user
    role = user.is_a?(Users::Admin) ? "Admin" : "Regular"
    layout = Components::Layouts::ApplicationLayout.new(
      title: "Profile - AgentC",
      content: "<h1>Profile</h1><p>Account type: #{role}</p>",
      current_path: request.path,
      import_map_html: AssetConfig.import_map_html,
      logged_in: "true",
      user_email: user.email
    )
    context.response.content_type = "text/html"
    context.response.print layout.render
  end

  def index : Nil
    # Build dashboard component
    dashboard = Components::Pages::DashboardComponent.new

    # Wrap in layout
    layout = Components::Layouts::ApplicationLayout.new(
      title: "Dashboard - AgentC",
      content: dashboard.render,
      current_path: request.path,
      logged_in: "true",
      user_email: current_user.email,
      import_map_html: AssetConfig.import_map_html,
      flash_success: flash[:success]?,
      flash_error: flash[:danger]?,
      flash_info: flash[:info]?
    )

    context.response.content_type = "text/html"
    context.response.print layout.render
  end
end
