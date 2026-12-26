require "uri"

# Specs truncate both user tables. Always select the template's dedicated test
# database, including when the parent shell exports a development URL.
module DatabaseUrl
  def self.for_environment(environment : String) : String
    if environment == "test"
      database = "agentc_app_template_oss_test"
    else
      if url = ENV["DATABASE_URL"]? || ENV["DATABASE_URI"]?
        return url
      end
      database = ENV["DB_NAME"]? || "agentc_app_template_oss_development"
    end

    host = ENV["DB_HOST"]? || "127.0.0.1"
    port = ENV["DB_PORT"]? || "5432"
    user = URI.encode_www_form(ENV["DB_USER"]? || `whoami`.strip, space_to_plus: false)
    password = ENV["DB_PASSWORD"]? || ""
    credentials = password.empty? ? user : "#{user}:#{URI.encode_www_form(password, space_to_plus: false)}"
    "postgres://#{credentials}@#{host}:#{port}/#{database}"
  end
end
