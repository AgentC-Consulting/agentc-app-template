require "../../views/components/forms/login_form_component"
require "../../views/components/layouts/application_layout"

# Handles public sign-in form rendering and credential submission.
class Public::SessionController < ApplicationController
  private struct LoginResponse
    include JSON::Serializable
    getter redirect_url : String

    def initialize(@redirect_url : String)
    end
  end

  # Renders the sign-in form with a CSRF token and any prior error flash.
  def new : Nil
    form = Components::Forms::LoginFormComponent.new(
      csrf_token: csrf_token,
      email_value: params["email"]?,
      error_message: flash[:danger]?
    )
    layout = Components::Layouts::ApplicationLayout.new(
      title: "Sign In - AgentC",
      content: form.render,
      import_map_html: AssetConfig.import_map_html,
      current_path: request.path,
      logged_in: "false",
      flash_success: flash[:success]?,
      flash_warning: flash[:warning]?,
      flash_info: flash[:info]?
    )
    context.response.content_type = "text/html"
    context.response.print layout.render
  end

  # Authenticates submitted credentials, rotates the session on success, and
  # responds with either an HTML redirect or a JSON redirect payload.
  def create : String
    email = params["email"]? || ""
    password = params["password"]? || ""
    if user = authenticate(email, password)
      context.regenerate_session!
      session[:user_id] = user.id
      role = user.is_a?(Users::Admin) ? AccessRules::Role::Admin : AccessRules::Role::Regular
      session[:user_type] = AccessRules.session_user_type(role)
      flash[:info] = "Successfully logged in!"
      destination = "/dashboard"
    else
      flash[:danger] = "There was a problem with the email or password. Please try again."
      destination = "/login"
    end

    respond_with do
      html { redirect_to destination }
      json { LoginResponse.new(destination).to_json }
    end
  end

  private def authenticate(email : String, password : String) : CurrentUser?
    return unless AccessRules.credentials_acceptable?(email, password)
    Users::Regular.authenticate(email, password) || Users::Admin.authenticate(email, password)
  end
end
