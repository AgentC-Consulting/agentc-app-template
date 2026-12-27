require "spec"
require "../../config/database_url"

# The same boundary input is absent for an ordinary setting and present for a password.
private ONE_SPACE = " "

private def with_database_env(values : Hash(String, String), &) : Nil
  keys = ["DATABASE_URL", "DATABASE_URI", "DB_NAME", "DB_HOST", "DB_PORT", "DB_USER", "DB_PASSWORD", "USER", "APP_ENV", "AMBER_ENV"]
  saved = {} of String => String?
  keys.each do |key|
    saved[key] = ENV[key]?
  end
  begin
    keys.each do |key|
      if val = values[key]?
        ENV[key] = val
      else
        ENV.delete(key)
      end
    end
    yield
  ensure
    saved.each do |key, original|
      if original
        ENV[key] = original
      else
        ENV.delete(key)
      end
    end
  end
end

describe DatabaseUrl do
  describe ".for_environment" do
    it "proves all plain-word rules across every combination of environment and settings" do
      cases = 0_u32
      started_at = Time.instant
      ["test", "development", "production"].each do |env|
        [nil, "", " ", "postgres://primary@db:5433/first"].each do |url|
          [nil, "", " ", "postgres://secondary@db:5434/second"].each do |uri|
            [nil, "", " ", "custom_db"].each do |database|
              [nil, "", " ", "db.internal"].each do |host|
                [nil, "", " ", "5439"].each do |port|
                  [nil, "", " ", " dev user+1@x "].each do |user|
                    [nil, "", " ", " p@ss:w/rd#1 %20+ "].each do |password|
                      [nil, "", " ", " shell user+0 "].each do |fallback|
                        settings = DatabaseUrl::Settings.new(url, uri, database, host, port, user, password, fallback)
                        address = DatabaseUrl.for_environment(env, settings)
                        if rule = DatabaseUrl.violated_rule(env, settings.raw, address)
                          fail %(Rule failed: "#{rule}" for #{env}, #{settings.raw.inspect}, #{address.inspect})
                        end
                        cases += 1_u32
                      end
                    end
                  end
                end
              end
            end
          end
        end
      end
      elapsed = (Time.instant - started_at).total_seconds
      cases.should eq(196_608_u32)
      STDERR.printf("  [proof:DatabaseUrl] %d cases in %.4fs\n", cases, elapsed)
    end

    context "at the boundary" do
      it "omits the entire user part by default and with only a password" do
        expected = "postgres://127.0.0.1:5432/#{DatabaseUrl::TEST_DATABASE}"
        DatabaseUrl.for_environment("test", DatabaseUrl::Settings.new).should eq(expected)
        blank = DatabaseUrl::Settings.new(db_port: "   ", db_password: "agentc-placeholder:ignored", default_user: ONE_SPACE)
        DatabaseUrl.for_environment("test", blank).should eq(expected)
      end

      it "preserves padding and a one-space password" do
        settings = DatabaseUrl::Settings.new(db_user: " user ", db_password: ONE_SPACE)
        DatabaseUrl.for_environment("test", settings).should eq("postgres://%20user%20:%20@127.0.0.1:5432/#{DatabaseUrl::TEST_DATABASE}")
        owner = " postgres://owner/db "
        DatabaseUrl.for_environment("development", DatabaseUrl::Settings.new(database_url: owner)).should eq(owner)
      end

      it "prefers DATABASE_URL over DATABASE_URI outside test and omits colon when password is empty" do
        settings = DatabaseUrl::Settings.new(
          database_url: "postgres://primary@127.0.0.1:5432/app",
          database_uri: "postgres://secondary@127.0.0.1:5432/app",
          default_user: "postgres"
        )
        DatabaseUrl.for_environment("development", settings).should eq("postgres://primary@127.0.0.1:5432/app")

        no_password = DatabaseUrl::Settings.new(db_user: "postgres", db_password: "", default_user: "fallback")
        url = DatabaseUrl.for_environment("test", no_password)
        url.should eq("postgres://postgres@#{DatabaseUrl::DEFAULT_HOST}:#{DatabaseUrl::DEFAULT_PORT}/#{DatabaseUrl::TEST_DATABASE}")
      end
    end

    context "just past the boundary" do
      it "ignores owner URLs and DB_NAME in test and treats empty settings as unset" do
        settings = DatabaseUrl::Settings.new(
          database_url: "postgres://prod:secret@prod.internal:5432/prod_db",
          database_uri: "postgres://prod2:secret@prod.internal:5432/prod_db",
          db_name: "prod_db",
          db_host: "",
          db_port: "",
          db_user: "",
          db_password: "",
          default_user: "localuser"
        )
        url = DatabaseUrl.for_environment("test", settings)
        url.should eq("postgres://localuser@#{DatabaseUrl::DEFAULT_HOST}:#{DatabaseUrl::DEFAULT_PORT}/#{DatabaseUrl::TEST_DATABASE}")
        url.should_not contain("prod_db")
      end
    end
  end

  describe ".environment_name" do
    it "selects APP_ENV before AMBER_ENV" do
      with_database_env({"APP_ENV" => "production", "AMBER_ENV" => "test"}) do
        DatabaseUrl.environment_name.should eq("production")
      end
    end

    context "at the boundary" do
      it "uses AMBER_ENV when APP_ENV is empty or a space" do
        DatabaseUrl.environment_name("", "test").should eq("test")
        DatabaseUrl.environment_name(" ", "test").should eq("test")
      end
    end

    context "just past the boundary" do
      it "defaults to development when both are blank or missing" do
        DatabaseUrl.environment_name(" ", nil).should_not eq(" ")
        DatabaseUrl.environment_name(nil, nil).should eq("development")
        DatabaseUrl.environment_name(" ", "").should eq("development")
        DatabaseUrl.environment_name("", "  ").should eq("development")
      end
    end
  end

  describe "Settings.from_env" do
    it "asks whoami only after both owner addresses, DB_USER and USER are inapplicable" do
      calls = 0_u8
      lookup = -> { calls += 1_u8; "local" }
      ["DATABASE_URL", "DATABASE_URI"].each do |key|
        with_database_env({key => "postgres://owner/db"}) do
          DatabaseUrl::Settings.from_env(environment: "development", whoami: lookup).default_user.should be_nil
          calls.should eq(0)
        end
      end
      with_database_env({"DB_USER" => "explicit"}) do
        DatabaseUrl::Settings.from_env(environment: "test", whoami: lookup).effective_user.should eq("explicit")
        calls.should eq(0)
      end
      with_database_env({"DATABASE_URL" => "postgres://owner/db", "DB_USER" => " ", "USER" => " shell "}) do
        DatabaseUrl::Settings.from_env(environment: "test", whoami: lookup).effective_user.should eq(" shell ")
        URI.parse(DatabaseUrl.for_environment("test")).user.should eq(" shell ")
        calls.should eq(0)
      end
      with_database_env({"DATABASE_URL" => "postgres://owner/db", "USER" => " "}) do
        DatabaseUrl::Settings.from_env(environment: "test", whoami: lookup).effective_user.should eq("local")
        calls.should eq(1)
        DatabaseUrl::Settings.from_env(environment: "test", whoami: -> { " " }).effective_user.should be_nil
      end
    end

    it "uses the first applicable source for blank owner addresses and absent user names" do
      with_database_env({"DATABASE_URL" => " ", "DATABASE_URI" => "", "DB_PORT" => " "}) do
        settings = DatabaseUrl::Settings.from_env(whoami: -> { "local" })
        DatabaseUrl.for_environment("development", settings).should eq("postgres://local@127.0.0.1:5432/#{DatabaseUrl::DEFAULT_DATABASE}")
        missing = DatabaseUrl::Settings.from_env(whoami: -> { "" })
        DatabaseUrl.for_environment("development", missing).should eq("postgres://127.0.0.1:5432/#{DatabaseUrl::DEFAULT_DATABASE}")
      end
    end

    it "reads ENV once at the edge and normalizes empty strings to nil" do
      with_database_env({
        "DATABASE_URL" => "",
        "DATABASE_URI" => "postgres://uri-owner@db.local:5432/app",
        "DB_HOST"      => "",
        "DB_PORT"      => "5433",
        "DB_USER"      => "edge user",
        "DB_PASSWORD"  => "agentc-placeholder:db@pass#1",
      }) do
        settings = DatabaseUrl::Settings.from_env(default_user: "ignored")
        settings.database_url.should be_nil
        settings.database_uri.should eq("postgres://uri-owner@db.local:5432/app")
        settings.db_host.should be_nil
        settings.db_port.should eq("5433")
        settings.db_user.should eq("edge user")
        settings.db_password.should eq("agentc-placeholder:db@pass#1")

        DatabaseUrl.for_environment("development", settings).should eq("postgres://uri-owner@db.local:5432/app")
        test_uri = URI.parse(DatabaseUrl.for_environment("test", settings))
        test_uri.host.should eq(DatabaseUrl::DEFAULT_HOST)
        test_uri.port.should eq(5433)
        test_uri.user.should eq("edge user")
        test_uri.password.should eq("agentc-placeholder:db@pass#1")
        test_uri.path.should eq("/#{DatabaseUrl::TEST_DATABASE}")
      end
    end
  end
end
