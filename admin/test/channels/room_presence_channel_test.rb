require "test_helper"

class ApplicationCable::ConnectionTest < ActionCable::Connection::TestCase
  test "connects with authenticated user" do
    user = users(:one)
    session = user.sessions.create!
    cookies.signed[:session_id] = session.id

    connect

    assert_equal user, connection.current_user
    assert_not_nil connection.viewer_token
  end

  test "connects as anonymous visitor when unauthenticated" do
    connect

    assert_nil connection.current_user
    assert_not_nil connection.viewer_token
  end
end

class RoomPresenceChannelTest < ActionCable::Channel::TestCase
  setup do
    @room = rooms(:one)
    @user = users(:one)
  end

  test "subscribes authenticated user and broadcasts viewers update" do
    stub_connection current_user: @user, viewer_token: "token-user-1"

    assert_difference -> { @room.room_viewers.count }, 1 do
      subscribe(room_id: @room.hashid)
    end

    assert subscription.confirmed?
    assert_equal 1, @room.active_viewers_count
    assert_equal [ @user ], @room.active_viewers[:registered_users]

    assert_difference -> { @room.room_viewers.count }, -1 do
      unsubscribe
    end

    assert_equal 0, @room.active_viewers_count
  end

  test "subscribes anonymous visitor and counts distinct anonymous connections" do
    stub_connection current_user: nil, viewer_token: "anon-token-1"
    subscribe(room_id: @room.hashid)

    assert subscription.confirmed?
    assert_equal 1, @room.active_viewers_count
    assert_equal 1, @room.active_viewers[:anonymous_count]
    assert_empty @room.active_viewers[:registered_users]
  end

  test "broadcasts localized anonymous label for both vi and en streams" do
    stub_connection current_user: nil, viewer_token: "anon-token-locale"

    assert_broadcasts("room_#{@room.hashid}_viewers_vi", 2) do
      assert_broadcasts("room_#{@room.hashid}_viewers_en", 2) do
        subscribe(room_id: @room.hashid)
      end
    end

    vi_messages = broadcasts("room_#{@room.hashid}_viewers_vi")
    en_messages = broadcasts("room_#{@room.hashid}_viewers_en")

    assert_includes vi_messages.last, "Ẩn danh"
    assert_includes en_messages.last, "Anonymous"
  end

  test "deduplicates multiple tabs for the same registered user" do
    @room.room_viewers.create!(user: @user, viewer_token: "tab-1")
    @room.room_viewers.create!(user: @user, viewer_token: "tab-2")

    assert_equal 1, @room.active_viewers_count
    assert_equal [ @user ], @room.active_viewers[:registered_users]
  end
end
