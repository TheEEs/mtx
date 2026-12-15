class RoomViewer < ApplicationRecord
  ACTIVE_WINDOW = 2.minutes

  belongs_to :room
  belongs_to :user, optional: true

  validates :viewer_token, presence: true, uniqueness: { scope: :room_id }

  scope :active, -> { where(updated_at: ACTIVE_WINDOW.ago..) }

  def display_name
    user.present? ? user.email_address : I18n.t("room_viewers.anonymous")
  end
end
