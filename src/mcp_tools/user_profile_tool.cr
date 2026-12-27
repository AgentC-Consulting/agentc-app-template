module McpTools
  # Read-only MCP tool returning profile details for the authenticated account.
  class UserProfileTool < BaseTool
    # Serializable profile summary returned by `UserProfileTool#execute`.
    record Profile, id : Int64, email : String, user_type : String, created_at : Time? do
      include JSON::Serializable
    end

    # Serializable success envelope wrapping a `Profile`.
    record Result, profile : Profile do
      include JSON::Serializable

      # Always `true` for successful profile responses.
      getter success : Bool = true
    end

    # Allows either signed-in account type to read its own profile.
    def permission : AccessRules::Permission
      AccessRules::Permission::SignedIn
    end

    # Returns metadata advertising the `user_profile` tool and its required `action` field.
    def metadata : Metadata
      Metadata.new("user_profile", "View your profile with action get", MCProtocol::ToolInputSchema.new(required: ["action"]))
    end

    # Returns the signed-in user's profile for `"get"`, or a refusal JSON payload otherwise.
    #
    # Regular and admin ids are independent sequences. The pipe already loaded
    # the exact account, so a second lookup by numeric id could switch users.
    def execute(input : ToolRequest, user : CurrentUser) : String
      case AccessRules.decide_tool(McpTools.role_for(user), permission, input.action)
      when AccessRules::ToolOutcome::Done
        id = user.id || raise Amber::Exceptions::Forbidden.new("User authentication required")
        Result.new(Profile.new(id, user.email, user.class.name, user.created_at)).to_json
      when AccessRules::ToolOutcome::NotBuiltYet
        Refusal.new("Profile updates require editable profile fields").to_json
      when AccessRules::ToolOutcome::BadRequest
        Refusal.new("Expected action get").to_json
      else
        Refusal.new("You don't have permission to execute this tool").to_json
      end
    end
  end
end
