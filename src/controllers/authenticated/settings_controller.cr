require "html"
require "../../views/components/layouts/application_layout"

# Authenticated account settings. Shows the current user's own information.
class Authenticated::SettingsController < Authenticated::BaseAuthenticatedController
  def index
    user = current_user.not_nil!
    account_type = user.is_a?(Users::Admin) ? "Admin" : "Regular"

    content = String.build do |html|
      html << "<div data-component=\"settings\" class=\"max-w-2xl mx-auto\">"
      html << "<h1 class=\"text-2xl font-bold text-gray-900 mb-6\">Account Settings</h1>"
      html << "<dl class=\"divide-y divide-gray-200 bg-white shadow rounded-lg px-6\">"
      html << setting_row("Email", HTML.escape(user.email))
      html << setting_row("Account type", account_type)
      html << "</dl>"
      html << "</div>"
    end

    layout = Components::Layouts::ApplicationLayout.new(
      title: "Settings - AgentC",
      content: content,
      current_path: request.path,
      logged_in: "true",
      user_email: user.email,
      flash_success: flash[:success]?,
      flash_error: flash[:danger]?
    )
    context.response.content_type = "text/html"
    context.response.print layout.render
  end

  private def setting_row(label : String, value : String) : String
    "<div class=\"py-4 flex justify-between text-sm\">" \
    "<dt class=\"font-medium text-gray-500\">#{label}</dt>" \
    "<dd class=\"text-gray-900\" data-field=\"#{label.downcase}\">#{value}</dd></div>"
  end
end
