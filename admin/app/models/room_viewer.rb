class RoomViewer < ApplicationRecord
  ACTIVE_WINDOW = 2.minutes
  # 5 phút (> 2x ACTIVE_WINDOW và 5x chu kỳ ping 60s) để tránh xóa nhầm khi mạng/worker trễ nhẹ
  STALE_AFTER = 5.minutes

  belongs_to :room
  belongs_to :user, optional: true

  validates :viewer_token, presence: true, uniqueness: { scope: :room_id }

  scope :active, -> { where(updated_at: ACTIVE_WINDOW.ago..) }
  scope :stale, ->(before: STALE_AFTER.ago) { where(updated_at: ...before) }

  def self.cleanup_stale!(before: STALE_AFTER.ago)
    stale_scope = stale(before: before)
    affected_room_ids = stale_scope.distinct.pluck(:room_id)
    deleted_count = stale_scope.delete_all

    if deleted_count > 0 && affected_room_ids.any?
      Room.where(id: affected_room_ids).find_each(&:broadcast_viewers_update)
    end

    deleted_count
  end

  def display_name
    user.present? ? user.email_address : I18n.t("room_viewers.anonymous")
  end
end
