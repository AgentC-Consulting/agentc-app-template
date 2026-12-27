require "crypto/bcrypt/password"
require "grant"

module Users
  class Regular < Grant::Base
    connection pg
    table regular_users

    column id : Int64, primary: true
    column email : String = ""
    column password_digest : String = ""
    column last_login_at : Time?
    timestamps

    # Virtual attributes for password handling
    property password : String?
    property password_confirmation : String?

    validates_presence_of :email, message: "is required"
    validates_uniqueness_of :email, message: "must be unique"

    # Callbacks
    before_save :hash_password

    # Authentication methods
    def authenticate(password : String) : Regular?
      return if password_digest.empty?

      if Crypto::Bcrypt::Password.new(password_digest).verify(password)
        self
      end
    end

    private def hash_password
      if password = @password
        self.password_digest = Crypto::Bcrypt::Password.create(password).to_s
      end
    end

    # Class methods for authentication
    def self.find_by_email(email : String) : Regular?
      find_by(email: email)
    end

    def self.authenticate(email : String, password : String) : Regular?
      user = find_by_email(email)
      return unless user
      user.authenticate(password)
    end
  end
end
