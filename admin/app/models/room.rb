class Room < ApplicationRecord
    has_secure_password validations: false

    belongs_to :user, optional: true
    has_many :favorites, dependent: :destroy
    has_many :favorited_by_users, through: :favorites, source: :user
    has_many :room_viewers, dependent: :destroy
    include Hashid::Rails
    validates :name, :description, :owner, :valid_to, :valid_from, presence: true
    validates :name, uniqueness: true
    validate :valid_from_must_be_less_than_valid_to
    validates :stream_id, uniqueness: true, unless: -> { stream_id.blank? }

    before_validation :clear_password_if_public

    scope :public_rooms, -> { where(is_public: true) }
    scope :private_rooms, -> { where(is_public: false) }

    def password_protected?
      !is_public? && password_digest.present?
    end

    def expired?
        valid_to.present? && Time.current > valid_to
    end

    def not_started?
        valid_from.present? && Time.current < valid_from
    end

    def available?
        !expired? && !not_started?
    end

    def active_viewers
        viewers = room_viewers.active.eager_load(:user).order(:created_at).to_a
        registered_users = []
        seen_user_ids = {}
        anonymous_count = 0

        viewers.each do |viewer|
          if viewer.user_id.nil?
            anonymous_count += 1
          elsif !seen_user_ids[viewer.user_id]
            seen_user_ids[viewer.user_id] = true
            registered_users << viewer.user if viewer.user
          end
        end

        {
          registered_users: registered_users,
          anonymous_count: anonymous_count,
          total_count: registered_users.size + anonymous_count
        }
    end

    def active_viewers_count
        active_viewers[:total_count]
    end

    def broadcast_viewers_update
        viewers = active_viewers
        I18n.available_locales.each do |locale|
            I18n.with_locale(locale) do
                Turbo::StreamsChannel.broadcast_replace_to(
                    "room_#{hashid}_viewers_#{locale}",
                    target: "room_#{hashid}_viewers_count",
                    partial: "rooms/viewers_count",
                    locals: { room: self, viewers: viewers }
                )
                Turbo::StreamsChannel.broadcast_replace_to(
                    "room_#{hashid}_viewers_#{locale}",
                    target: "room_#{hashid}_viewers_list",
                    partial: "rooms/viewers_list",
                    locals: { room: self, viewers: viewers }
                )
                Turbo::StreamsChannel.broadcast_replace_to(
                    "rooms_list_viewers_#{locale}",
                    target: "room_list_viewers_#{hashid}",
                    partial: "rooms/list_viewers_count",
                    locals: { room: self, viewers: viewers }
                )
            end
        end
    end

    def jwt
        payload = {
            exp: self.valid_to.to_i,
            nbf: self.valid_from.to_i,
            id: self.hashid,
            name: self.name
          # updated_at: self.updated_at.to_i
        }
        JWT.encode(payload, Rails.application.credentials.secret_key_base, "HS512")
    end

    def toggle_stream
        res = HTTParty.post(
          "http://mediamtx:7498/v3/webrtcsessions/kick/#{stream_id}"
        )
        res.code == 200
    end

    private
    def clear_password_if_public
      self.password_digest = nil if is_public?
    end

    def valid_from_must_be_less_than_valid_to
        if (valid_to && valid_from) and valid_from >= valid_to
            formatted_time = I18n.l(valid_to, format: :long)
            errors.add(:valid_from, I18n.t("errors.messages.less_than", count: formatted_time))
        end
    end
end
