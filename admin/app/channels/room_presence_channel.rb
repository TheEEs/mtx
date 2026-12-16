class RoomPresenceChannel < ApplicationCable::Channel
  periodically every: 60.seconds do
    ping
  end

  def subscribed
    @room = Room.find(params[:room_id])
    viewer = @room.room_viewers.find_or_initialize_by(viewer_token: connection.viewer_token)
    viewer.user = current_user
    viewer.save!
    @room.broadcast_viewers_update
  rescue ActiveRecord::RecordNotFound
    reject
  end

  def unsubscribed
    return unless @room

    @room.room_viewers.where(viewer_token: connection.viewer_token).delete_all
    @room.broadcast_viewers_update
  end

  def ping
    return unless @room

    @room.room_viewers.find_by(viewer_token: connection.viewer_token)&.touch
  end
end
