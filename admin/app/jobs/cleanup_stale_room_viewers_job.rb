class CleanupStaleRoomViewersJob < ApplicationJob
  queue_as :default

  def perform
    RoomViewer.cleanup_stale!
  end
end
