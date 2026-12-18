require "test_helper"

class RoomsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @other_user = users(:two)
    @room = rooms(:one)
    @other_room = rooms(:two)
    @private_room = rooms(:private_room)
    sign_in_as(@user)
  end

  test "should get index with only current_user rooms" do
    get rooms_url
    assert_response :success
    assert_select "a", text: @room.name
    assert_select "a", text: @other_room.name, count: 0
  end

  test "should redirect unauthenticated users from index" do
    sign_out
    get rooms_url
    assert_redirected_to new_session_url
  end

  test "should get new" do
    get new_room_url
    assert_response :success
  end

  test "should create room for current_user with is_public setting" do
    assert_difference("Room.count") do
      post rooms_url, params: {
        room: {
          description: @room.description,
          name: "New Channel #{SecureRandom.hex(4)}",
          owner: @room.owner,
          valid_from: @room.valid_from,
          valid_to: @room.valid_to,
          is_public: false,
          password: "mysecretpassword"
        }
      }
    end

    created_room = Room.last
    assert_equal @user.id, created_room.user_id
    assert_equal false, created_room.is_public
    assert created_room.password_protected?
    assert created_room.authenticate("mysecretpassword")
    assert_redirected_to room_url(created_room)
  end

  test "should create private room without password when password is omitted" do
    assert_difference("Room.count") do
      post rooms_url, params: {
        room: {
          description: @room.description,
          name: "Private No Pass Channel #{SecureRandom.hex(4)}",
          owner: @room.owner,
          valid_from: @room.valid_from,
          valid_to: @room.valid_to,
          is_public: false
        }
      }
    end

    created_room = Room.last
    assert_equal @user.id, created_room.user_id
    assert_equal false, created_room.is_public
    assert_nil created_room.password_digest
    assert_not created_room.password_protected?
    assert_redirected_to room_url(created_room)
  end

  test "should allow registered user to view private room directly when room has no password" do
    private_no_pass = rooms(:private_room_no_password)
    private_no_pass.update!(valid_from: 1.hour.ago, valid_to: 2.hours.from_now)
    get room_url(private_no_pass)
    assert_response :success
    assert_select "video#playing_video", count: 1
    assert_select "input#password", count: 0
  end

  test "should allow unauthenticated visitor to view public room" do
    sign_out
    get room_url(@room)
    assert_response :success
  end

  test "should redirect unauthenticated visitor from private room to login" do
    sign_out
    get room_url(@private_room)
    assert_redirected_to new_session_url
    assert_equal I18n.t("pundit.unauthenticated"), flash[:alert]
  end

  test "should prompt non-owner registered user for password when accessing private room" do
    @private_room.update!(valid_from: 1.hour.ago, valid_to: 2.hours.from_now)
    # First access renders unlock form
    get room_url(@private_room)
    assert_response :success
    assert_select "input#password", count: 1
    assert_select "video#playing_video", count: 0

    # Wrong password renders unprocessable_entity
    post unlock_room_url(@private_room), params: { password: "wrongpassword" }
    assert_response :unprocessable_entity
    assert_equal I18n.t("rooms.invalid_password"), flash[:alert]

    # Correct password unlocks and redirects to room
    post unlock_room_url(@private_room), params: { password: "secret123" }
    assert_redirected_to room_url(@private_room)
    assert_equal I18n.t("rooms.unlock_success"), flash[:notice]

    # Following redirect now displays the video player
    follow_redirect!
    assert_response :success
    assert_select "video#playing_video", count: 1
  end

  test "should allow owner to view private room directly without entering password" do
    @private_room.update!(valid_from: 1.hour.ago, valid_to: 2.hours.from_now)
    sign_in_as(users(:two)) # Owner of @private_room
    get room_url(@private_room)
    assert_response :success
    assert_select "video#playing_video", count: 1
    assert_select "input#password", count: 0
  end

  test "should show room with video player when active for owner" do
    @room.update!(valid_from: 1.hour.ago, valid_to: 2.hours.from_now)
    get room_url(@room)
    assert_response :success
    assert_select "video#playing_video", count: 1
    # Owner should see toggle stream button and WHIP config box
    assert_select "#toggle_stream_#{@room.hashid}_1", count: 1
    assert_select "h2", text: I18n.t("room_show.whip_title"), count: 1
    assert_select "button[data-controller='share']", count: 1
    assert_select "#share_room_#{@room.hashid}", count: 1
    # Owner should see screen share controls and modal
    assert_select "#screen_share_btn", count: 1
    assert_select "dialog[data-screen-share-target='modal']", count: 1
    assert_select "select[data-screen-share-target='videoCodecSelect']", count: 1
    assert_select "select[data-screen-share-target='audioCodecSelect']", count: 1
    assert_select "div[data-screen-share-target='unsupportedView']", count: 1
  end

  test "should not show toggle stream button or whip config box to non-owner" do
    @other_room.update!(valid_from: 1.hour.ago, valid_to: 2.hours.from_now)
    get room_url(@other_room)
    assert_response :success
    # Non-owner should NOT see toggle stream button or WHIP config box, but CAN see share button
    assert_select "#toggle_stream_#{@other_room.hashid}_1", count: 0
    assert_select "h2", text: I18n.t("room_show.whip_title"), count: 0
    assert_select "button[data-controller='share']", count: 1
    assert_select "#screen_share_btn", count: 0
  end

  test "anonymous user or non-owner cannot find room JWT in server HTML response" do
    @other_room.update!(valid_from: 1.hour.ago, valid_to: 2.hours.from_now)
    jwt = @other_room.jwt

    # Non-owner signed-in user
    get room_url(@other_room)
    assert_response :success
    assert_not_includes response.body, jwt

    # Anonymous visitor
    sign_out
    get room_url(@other_room)
    assert_response :success
    assert_not_includes response.body, jwt
  end

  test "should show unavailable notice and no video player when room is expired" do
    @room.update!(valid_from: 2.days.ago, valid_to: 1.day.ago)
    get room_url(@room)
    assert_response :success
    assert_select "video#playing_video", count: 0
    assert_select "h2", text: I18n.t("room_show.unavailable_title")
  end

  test "should show not started notice and no video player when room is not started" do
    @room.update!(valid_from: 1.day.from_now, valid_to: 2.days.from_now)
    get room_url(@room)
    assert_response :success
    assert_select "video#playing_video", count: 0
    assert_select "h2", text: I18n.t("room_show.unavailable_title")
  end

  test "should get edit for owner" do
    get edit_room_url(@room)
    assert_response :success
  end

  test "should not get edit for other user's room" do
    get edit_room_url(@other_room)
    assert_redirected_to root_url
    assert_equal I18n.t("pundit.not_authorized"), flash[:alert]
  end

  test "should update room for owner" do
    patch room_url(@room), params: { room: { description: @room.description, name: @room.name, owner: @room.owner, valid_from: @room.valid_from, valid_to: @room.valid_to, is_public: false, password: "newpassword123" } }
    assert_redirected_to room_url(@room)
    assert_equal false, @room.reload.is_public
    assert @room.authenticate("newpassword123")
  end

  test "should update room to private without password" do
    patch room_url(@room), params: { room: { is_public: false } }
    assert_redirected_to room_url(@room)
    assert_equal false, @room.reload.is_public
    assert_nil @room.password_digest
  end

  test "should not update other user's room" do
    patch room_url(@other_room), params: { room: { name: "Hacked" } }
    assert_redirected_to root_url
    assert_not_equal "Hacked", @other_room.reload.name
    assert_equal I18n.t("pundit.not_authorized"), flash[:alert]
  end

  test "should destroy room for owner" do
    assert_difference("Room.count", -1) do
      delete room_url(@room)
    end

    assert_redirected_to rooms_url
  end

  test "should not destroy other user's room" do
    assert_no_difference("Room.count") do
      delete room_url(@other_room)
    end

    assert_redirected_to root_url
    assert_equal I18n.t("pundit.not_authorized"), flash[:alert]
  end

  test "should authenticate mediamtx auth request with custom internal host header" do
    post rooms_auth_url,
      params: { path: @room.hashid, token: @room.jwt, id: "stream-session-123" },
      headers: { "Host" => "admin-web-72355eaddfbaefb06618512e9b4318dad40b2b17" }
    assert_response :success
    assert_equal "OK", response.body
    assert_equal "stream-session-123", @room.reload.stream_id
  end

  test "should reject mediamtx auth request with invalid token" do
    post rooms_auth_url,
      params: { path: @room.hashid, token: "invalid-token", id: "stream-session-123" },
      headers: { "Host" => "admin-web-72355eaddfbaefb06618512e9b4318dad40b2b17" }
    assert_response :unauthorized
    assert_equal "Error", response.body
  end

  test "should clear room stream_id and all room viewers when mediamtx calls unavailable with valid secret" do
    sign_out
    @room.update!(stream_id: "stream-session-123")
    @room.room_viewers.create!(user: @user, viewer_token: "viewer-1")
    @room.room_viewers.create!(user: nil, viewer_token: "viewer-2")

    with_webhook_secret("test-webhook-secret") do
      assert_broadcasts("room_#{@room.hashid}_viewers_vi", 2) do
        assert_broadcasts("room_#{@room.hashid}_viewers_en", 2) do
          assert_broadcasts("rooms_list_viewers_vi", 1) do
            assert_broadcasts("rooms_list_viewers_en", 1) do
              delete unavailable_room_url(@room),
                params: { stream_id: "stream-session-123" }.to_json,
                headers: {
                  "Host" => "kamal-proxy",
                  "Content-Type" => "application/json",
                  "X-Webhook-Secret" => "test-webhook-secret"
                }
            end
          end
        end
      end

      assert_response :success
      assert_equal "OK", response.body
      assert_nil @room.reload.stream_id
      assert_equal 0, @room.room_viewers.count
    end
  end

  test "should reject unavailable request when webhook secret is missing or invalid" do
    sign_out
    @room.update!(stream_id: "stream-session-123")
    with_webhook_secret("test-webhook-secret") do
      delete unavailable_room_url(@room),
        params: { stream_id: "stream-session-123" }.to_json,
        headers: {
          "Host" => "kamal-proxy",
          "Content-Type" => "application/json",
          "X-Webhook-Secret" => "wrong-secret"
        }

      assert_response :unauthorized
      assert_equal "Error", response.body
      assert_equal "stream-session-123", @room.reload.stream_id
    end
  end

  test "should not clear stream_id when stream_id is missing or does not match" do
    sign_out
    @room.update!(stream_id: "stream-session-123")
    with_webhook_secret("test-webhook-secret") do
      delete unavailable_room_url(@room),
        params: { stream_id: "wrong-stream-id" }.to_json,
        headers: {
          "Host" => "app:3000",
          "Content-Type" => "application/json",
          "X-Webhook-Secret" => "test-webhook-secret"
        }

      assert_response :unprocessable_entity
      assert_equal "Error", response.body
      assert_equal "stream-session-123", @room.reload.stream_id

      delete unavailable_room_url(@room),
        headers: {
          "Host" => "app:3000",
          "Content-Type" => "application/json",
          "X-Webhook-Secret" => "test-webhook-secret"
        }

      assert_response :unprocessable_entity
      assert_equal "Error", response.body
      assert_equal "stream-session-123", @room.reload.stream_id
    end
  end

  test "should return not found when unavailable is called for non-existent room" do
    sign_out
    with_webhook_secret("test-webhook-secret") do
      delete unavailable_room_url(id: "nonexistent"),
        params: { stream_id: "stream-session-123" }.to_json,
        headers: {
          "Host" => "kamal-proxy",
          "Content-Type" => "application/json",
          "X-Webhook-Secret" => "test-webhook-secret"
        }

      assert_response :not_found
      assert_equal "Error", response.body
    end
  end

  test "should display realtime viewers count button and localized viewer list modal on show" do
    @room.room_viewers.create!(user: @other_user, viewer_token: "viewer-user-2")
    @room.room_viewers.create!(user: nil, viewer_token: "viewer-anon-1")

    get room_url(@room)
    assert_response :success
    assert_select "[data-controller='room-presence']"
    assert_select "#viewers_count_btn_#{@room.hashid}"
    assert_select "#room_#{@room.hashid}_viewers_count", text: "2"
    assert_select "#viewers_modal_#{@room.hashid}" do
      assert_select "#room_#{@room.hashid}_viewers_list", text: /#{Regexp.escape(@other_user.email_address)}/
      assert_select "#room_#{@room.hashid}_viewers_list", text: /#{Regexp.escape(I18n.t("room_viewers.anonymous"))}/
    end

    # Switch locale to English and verify Anonymous label
    post set_locale_url(:en)
    get room_url(@room)
    assert_response :success
    assert_select "#room_#{@room.hashid}_viewers_list", text: /Anonymous/
  end

  private

  def with_webhook_secret(secret)
    previous = ENV["MEDIAMTX_WEBHOOK_SECRET"]
    ENV["MEDIAMTX_WEBHOOK_SECRET"] = secret
    yield
  ensure
    ENV["MEDIAMTX_WEBHOOK_SECRET"] = previous
  end
end
