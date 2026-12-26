require "amber/mailer"

# Compose each delivery separately so a reused UserMailer keeps no recipients.
class ApplicationMailer
  private class Message < Amber::Mailer::Base
    getter html_body : String

    def initialize(@html_body : String)
    end

    def text_body : Nil
      nil
    end
  end

  private def send_message(recipient : String, subject : String, content : String) : Amber::Mailer::DeliveryResult
    Message.new(content).to(recipient).subject(subject).deliver
  end
end
