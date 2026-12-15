require "test_helper"

class CleanupStaleRoomViewersJobTest < ActiveJob::TestCase
  test "perform cleans up stale room viewers" do
    room = rooms(:one)
    stale_viewer = room.room_viewers.create!(viewer_token: "job-stale-token")
    stale_viewer.update_column(:updated_at, (RoomViewer::STALE_AFTER + 1.minute).ago)

    fresh_viewer = room.room_viewers.create!(viewer_token: "job-fresh-token")

    CleanupStaleRoomViewersJob.perform_now

    assert_not RoomViewer.exists?(stale_viewer.id)
    assert RoomViewer.exists?(fresh_viewer.id)
  end
end
