require "uri"

# Builds PostgreSQL connection addresses from an environment name and typed settings.
#
# Specs truncate both user tables, so test runs always target the dedicated
# test database even when the parent shell exports a development URL.
module DatabaseUrl
  # Dedicated database name used whenever the environment is `"test"`.
  TEST_DATABASE = "agentc_app_template_oss_test"

  # Default database name used outside the test environment when `DB_NAME` is unset.
  DEFAULT_DATABASE = "agentc_app_template_oss_development"

  # Default PostgreSQL host used when `DB_HOST` is unset or blank.
  DEFAULT_HOST = "127.0.0.1"

  # Default PostgreSQL port used when `DB_PORT` is unset or blank.
  DEFAULT_PORT = "5432"

  # Selects the first nonblank application environment at the process boundary.
  def self.environment_name(app : String? = ENV["APP_ENV"]?, amber : String? = ENV["AMBER_ENV"]?) : String
    app.try(&.presence) || amber.try(&.presence) || "development"
  end

  # Preserves the original inputs so rules can check the address independently.
  record Raw, database_url : String?, database_uri : String?, db_name : String?,
    db_host : String?, db_port : String?, db_user : String?, db_password : String?, default_user : String?

  # Treats empty and whitespace-only settings as unset. A password keeps every
  # character, including spaces. Only an empty password counts as unset.
  struct Settings
    # Holds the values before normalization.
    getter raw : Raw

    # Explicit `DATABASE_URL` override, or `nil` when unset or blank.
    getter database_url : String?

    # Explicit `DATABASE_URI` override, or `nil` when unset or blank.
    getter database_uri : String?

    # Explicit `DB_NAME` override outside tests, or `nil` when unset or blank.
    getter db_name : String?

    # Explicit `DB_HOST` override, or `nil` when unset or blank.
    getter db_host : String?

    # Explicit `DB_PORT` override, or `nil` when unset or blank.
    getter db_port : String?

    # Explicit `DB_USER` override, or `nil` when unset or blank.
    getter db_user : String?

    # Explicit `DB_PASSWORD` override, or `nil` when unset or empty.
    getter db_password : String?

    # Fallback user name used when `db_user` is unset or blank.
    getter default_user : String?

    # Builds normalized settings from optional raw strings.
    def initialize(
      database_url : String? = nil,
      database_uri : String? = nil,
      db_name : String? = nil,
      db_host : String? = nil,
      db_port : String? = nil,
      db_user : String? = nil,
      db_password : String? = nil,
      default_user : String? = nil,
    )
      @raw = Raw.new(database_url, database_uri, db_name, db_host, db_port, db_user, db_password, default_user)
      @default_user = present_or_nil(default_user)
      @database_url = present_or_nil(database_url)
      @database_uri = present_or_nil(database_uri)
      @db_name = present_or_nil(db_name)
      @db_host = present_or_nil(db_host)
      @db_port = present_or_nil(db_port)
      @db_user = present_or_nil(db_user)
      @db_password = db_password unless db_password.try(&.empty?)
    end

    # Consults USER and finally whoami only for a locally assembled address
    # without DB_USER. In tests even an exported owner address is inapplicable.
    def self.from_env(default_user : String? = nil, *, environment : String = DatabaseUrl.environment_name,
                      whoami : Proc(String) = -> { `whoami`.chomp }) : self
      url = ENV["DATABASE_URL"]?
      uri = ENV["DATABASE_URI"]?
      user = ENV["DB_USER"]?
      if environment == "test" || !(url.try(&.presence) || uri.try(&.presence))
        unless user.try(&.presence)
          default_user ||= ENV["USER"]?.try(&.presence) || whoami.call
        end
      end
      new(url, uri, ENV["DB_NAME"]?, ENV["DB_HOST"]?, ENV["DB_PORT"]?, user, ENV["DB_PASSWORD"]?, default_user)
    end

    # Returns the owner-supplied explicit URL (`DATABASE_URL` before `DATABASE_URI`), if any.
    def owner_url : String?
      @database_url || @database_uri
    end

    # Returns the effective user name after applying `default_user`.
    def effective_user : String?
      @db_user || @default_user
    end

    # Returns the effective host after applying `DEFAULT_HOST`.
    def effective_host : String
      @db_host || DEFAULT_HOST
    end

    # Returns the effective port after applying `DEFAULT_PORT`.
    def effective_port : String
      @db_port || DEFAULT_PORT
    end

    private def present_or_nil(value : String?) : String?
      return if value.nil? || value.blank?
      value
    end
  end

  # Checks only raw input and the final address. Literal expectations keep
  # mistakes in the builder's defaults and normalization visible to the walk.
  def self.violated_rule(environment : String, raw : Raw, address : String) : String?
    url = raw.database_url
    uri = raw.database_uri
    unless environment == "test"
      unless url.to_s.strip.empty?
        return "DATABASE_URL comes before DATABASE_URI" if !uri.to_s.strip.empty? && address != url
        return "outside tests the owner's address is used as given" unless address == url
        return
      end
      unless uri.to_s.strip.empty?
        return "outside tests the owner's address is used as given" unless address == uri
        return
      end
    end

    check_components(environment, raw, address)
  end

  private def self.check_components(environment : String, raw : Raw, address : String) : String?
    return "a blank setting counts as unset" if address.strip.empty?
    result = URI.parse(address)
    if environment == "test"
      return "a test run always uses the test database" unless result.path == "/agentc_app_template_oss_test"
    else
      database = raw.db_name.to_s.strip.empty? ? "agentc_app_template_oss_development" : raw.db_name
      return "DB_NAME selects the database outside tests" unless result.path == "/#{database}"
    end
    return "assembled addresses use PostgreSQL" unless result.scheme == "postgres"
    check_endpoint(raw, result) || check_credentials(raw, address, result)
  rescue URI::Error
    "assembled addresses must be valid PostgreSQL addresses"
  end

  private def self.check_endpoint(raw : Raw, result : URI) : String?
    host = raw.db_host.to_s.strip.empty? ? "127.0.0.1" : raw.db_host
    port = raw.db_port.to_s.strip.empty? ? "5432" : raw.db_port
    return "the host defaults to 127.0.0.1 when unset" unless result.host == host
    return "the port defaults to 5432 when unset" unless result.port.to_s == port

    nil
  end

  private def self.check_credentials(raw : Raw, address : String, result : URI) : String?
    user = raw.db_user.to_s.strip.empty? ? raw.default_user : raw.db_user
    if user.to_s.strip.empty?
      if (raw.default_user || raw.db_user) && result.user.to_s.size > 0
        return "a blank setting counts as unset"
      end
      return "without a user the address omits the entire user part" if address.includes?('@') || result.user || result.password
    else
      password = raw.db_password.to_s.empty? ? nil : raw.db_password
      return "user name and password arrive unchanged after decoding" unless result.user == user && result.password == password
    end
    nil
  end

  # Resolves the PostgreSQL connection URL for *environment* and *settings*.
  #
  # When *environment* is `"test"`, owner URLs and `DB_NAME` are ignored so
  # test runs always isolate to `TEST_DATABASE`. Outside `"test"`,
  # `DATABASE_URL` takes precedence over `DATABASE_URI`, which takes precedence
  # over component `DB_*` settings.
  def self.for_environment(environment : String, settings : Settings = Settings.from_env(environment: environment)) : String
    if environment == "test"
      database = TEST_DATABASE
    else
      if url = settings.owner_url
        return url
      end
      database = settings.db_name || DEFAULT_DATABASE
    end

    credentials = ""
    if user = settings.effective_user
      encoded_user = URI.encode_www_form(user, space_to_plus: false)
      credentials = if password = settings.db_password
                      "#{encoded_user}:#{URI.encode_www_form(password, space_to_plus: false)}@"
                    else
                      "#{encoded_user}@"
                    end
    end
    "postgres://#{credentials}#{settings.effective_host}:#{settings.effective_port}/#{database}"
  end
end
