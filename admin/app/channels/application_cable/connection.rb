module ApplicationCable
  class Connection < ActionCable::Connection::Base
    identified_by :current_user, :viewer_token

    def connect
      self.current_user = find_verified_user
      self.viewer_token = SecureRandom.hex(16)
    end

    private
      def find_verified_user
        if (session = Session.find_by(id: cookies.signed[:session_id]))
          session.user
        end
      end
  end
end
