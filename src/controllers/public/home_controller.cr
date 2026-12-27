require "../../views/components/pages/home_page_component"
require "../../views/components/layouts/application_layout"

# Serves public marketing and landing pages.
class Public::HomeController < ApplicationController
  # Renders the home page with navigation reflecting the visitor's session state.
  def index : Nil
    # Build page component
    page = Components::Pages::HomePageComponent.new(
      logged_in: logged_in?.to_s
    )

    # Wrap in layout
    layout = Components::Layouts::ApplicationLayout.new(
      title: "AgentC - Modern Crystal Web Application Template",
      content: page.render,
      current_path: request.path,
      logged_in: logged_in?.to_s,
      user_email: current_user.try(&.email),
      import_map_html: AssetConfig.import_map_html,
      flash_success: flash[:success]?,
      flash_error: flash[:danger]?,
      flash_info: flash[:info]?
    )

    context.response.content_type = "text/html"
    context.response.print layout.render
  end
end
