# Union type for authenticated account models (`Users::Regular` or `Users::Admin`).
alias CurrentUser = Users::Regular | Users::Admin

# Extends `HTTP::Server::Context` with the resolved authenticated user and role tag.
class HTTP::Server::Context
  # Authenticated user loaded for the current request, or `nil` when anonymous.
  property current_user : CurrentUser?

  # Role tag (`"regular"` or `"admin"`) loaded from the session, or `nil`.
  property user_type : String?
end

# Loads `current_user` onto `HTTP::Server::Context` from the signed session.
class CurrentUserPipe < Amber::Pipe::Base
  # Resolves the signed-in account from session cookies before passing to the next pipe.
  def call(context : HTTP::Server::Context) : Nil
    user_id = context.session["user_id"]?
    role = AccessRules.role_from_session(context.session["user_type"]?)

    if user_id
      case role
      when AccessRules::Role::Regular
        if user = Users::Regular.find user_id
          context.current_user = user
          context.user_type = AccessRules.session_user_type(role)
        end
      when AccessRules::Role::Admin
        if user = Users::Admin.find user_id
          context.current_user = user
          context.user_type = AccessRules.session_user_type(role)
        end
      end
    end

    call_next(context)
  end
end

# Guards private routes by redirecting unauthenticated requests to `/login`.
class AuthenticateUser < Amber::Pipe::Base
  # Continues when a user is signed in; otherwise flashes a notice and redirects to `/login`.
  def call(context : HTTP::Server::Context) : Nil
    role = if user = context.current_user
             user.is_a?(Users::Admin) ? AccessRules::Role::Admin : AccessRules::Role::Regular
           else
             AccessRules::Role::Anonymous
           end

    if AccessRules.private_page_allowed?(role)
      call_next(context)
    else
      context.flash[:warning] = "Please Sign In"
      context.response.headers.add "Location", "/login"
      context.response.status_code = 302
    end
  end
end
