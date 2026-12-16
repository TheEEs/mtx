require "test_helper"

class RoomViewerTest < ActiveSupport::TestCase
  setup do
    @room = rooms(:one)
    @other_room = rooms(:two)
    @user = users(:one)
  end

  test "stale scope only selects records older than STALE_AFTER" do
    stale_viewer = @room.room_viewers.create!(user: @user, viewer_token: "stale-token")
    stale_viewer.update_column(:updated_at, 6.minutes.ago)

    fresh_viewer = @room.room_viewers.create!(user: nil, viewer_token: "fresh-token")
    fresh_viewer.update_column(:updated_at, 4.minutes.ago)

    assert_includes RoomViewer.stale, stale_viewer
    assert_not_includes RoomViewer.stale, fresh_viewer
  end

  test "cleanup_stale! deletes stale records and preserves active ones" do
    stale_viewer = @room.room_viewers.create!(user: @user, viewer_token: "stale-token")
    stale_viewer.update_column(:updated_at, 6.minutes.ago)

    active_viewer = @other_room.room_viewers.create!(user: nil, viewer_token: "active-token")
    active_viewer.update_column(:updated_at, 1.minute.ago)

    deleted_count = RoomViewer.cleanup_stale!

    assert_equal 1, deleted_count
    assert_not RoomViewer.exists?(stale_viewer.id)
    assert RoomViewer.exists?(active_viewer.id)
  end
end
