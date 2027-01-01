ENV["AMBER_ENV"] = "test"
ENV["AMBER_MAILER_ADAPTER"] = "memory"
ENV["APP_ENV"] = "test"

require "spec"
require "../config/application"
require "./support/count_sign_ins"

CountSignIns.watch(Amber::Server.handler)
Amber::Server.handler.prepare_pipelines

# Helper to create test users
module TestHelpers
  extend self

  SIX_CHARACTERS = "abcdef"

  def create_regular_user(email : String = "test@example.com", password : String = "agentc-placeholder:regular") : Users::Regular
    user = Users::Regular.new
    user.email = email
    user.password = password
    user.save!
    user
  end

  def create_admin_user(email : String = "admin@example.com", password : String = "agentc-placeholder:admin") : Users::Admin
    admin = Users::Admin.new
    admin.email = email
    admin.password = password
    admin.save!
    admin
  end
end

# Database cleanup before each test
Spec.before_each do
  # Clean up users between tests
  connection = Grant::Connections["pg"]
  if connection
    connection[:writer].open do |db|
      db.exec("TRUNCATE TABLE regular_users, admin_users RESTART IDENTITY CASCADE")
    end
  end
end
