require "../../views/components/forms/login_form_component"
require "../../views/components/layouts/application_layout"

class Public::SessionController < ApplicationController
  private struct LoginResponse
    include JSON::Serializable
    getter redirect_url : String

    def initialize(@redirect_url : String)
    end
  end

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

  def create : String
    email = params["email"]? || ""
    password = params["password"]? || ""
    if user = authenticate(email, password)
      context.regenerate_session!
      session[:user_id] = user.id
      session[:user_type] = user.is_a?(Users::Admin) ? "admin" : "regular"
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
    return if email.blank? || password.size < 6
    Users::Regular.authenticate(email, password) || Users::Admin.authenticate(email, password)
  end
end
