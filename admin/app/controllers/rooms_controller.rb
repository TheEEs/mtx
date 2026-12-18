class RoomsController < ApplicationController
  allow_unauthenticated_access only: [ :auth, :show, :unavailable ]
  skip_before_action :verify_authenticity_token, only: [ :auth, :unavailable ]
  before_action :verify_mediamtx_webhook!, only: [ :unavailable ]
  before_action :set_room, only: %i[ show edit update destroy toggle_stream unlock ]
  around_action :set_timezone, only: %i[ auth update create edit ]

  # GET /rooms or /rooms.json
  def index
    @rooms = policy_scope(Room)
    authorize Room
  end

  # GET /rooms/1 or /rooms/1.json
  def show
    unless room_unlocked?(@room)
      render :unlock and return
    end
    @whepURL = request.base_url
  end

  # POST /rooms/1/unlock
  def unlock
    if @room.is_public? || room_unlocked?(@room)
      redirect_to @room and return
    end

    if @room.authenticate(params[:password])
      session[:unlocked_room_ids] ||= []
      session[:unlocked_room_ids] << @room.id unless session[:unlocked_room_ids].include?(@room.id)
      redirect_to @room, notice: t("rooms.unlock_success")
    else
      flash.now[:alert] = t("rooms.invalid_password")
      render :unlock, status: :unprocessable_entity
    end
  end

  # GET /rooms/new
  def new
    @room = current_user.rooms.build(owner: current_user.email_address)
    authorize @room
  end

  # GET /rooms/1/edit
  def edit
  end

  # POST /rooms/auth

  def auth
    room_id = params[:path]
    stream_id = params[:id]
    room = Room.find(room_id)
    token = params[:token]
    payload, header = JWT.decode token, Rails.application.credentials.secret_key_base, true, { algorithm: "HS512" }
    if room.stream_id.present? || token != room.jwt || room.blocked
      raise "unauthorized"
    end
    if room.update(stream_id:)
      render plain: "OK", layout: false, status: :ok
    else
      raise "unauthorized"
    end
  rescue
    render plain: "Error", layout: false, status: :unauthorized
  end

  # POST /rooms or /rooms.json
  def create
    @room = current_user.rooms.build(room_params)
    @room.owner = current_user.email_address if @room.owner.blank?
    authorize @room
    respond_to do |format|
      if @room.save
        format.html { redirect_to @room, notice: I18n.t("flash.success.created", model: Room.model_name.human) }
        format.json { render :show, status: :created, location: @room }
      else
        format.html { render :new, status: :unprocessable_entity }
        format.json { render json: @room.errors, status: :unprocessable_entity }
      end
    end
  end

  # PATCH/PUT /rooms/1 or /rooms/1.json
  def update
    respond_to do |format|
      if @room.update(room_params)
        format.html { redirect_to @room, notice: I18n.t("flash.success.updated", model: Room.model_name.human), status: :see_other }
        format.json { render :show, status: :ok, location: @room }
      else
        format.html { render :edit, status: :unprocessable_entity }
        format.json { render json: @room.errors, status: :unprocessable_entity }
      end
    end
  end

  # DELETE /rooms/1 or /rooms/1.json
  def destroy
    @room.destroy!

    respond_to do |format|
      format.html { redirect_to rooms_path, notice: I18n.t("flash.success.deleted", model: Room.model_name.human), status: :see_other }
      format.json { head :no_content }
    end
  end

  # DELETE /room/1/stream
  def toggle_stream
    respond_to do |format|
      @room.blocked = !@room.blocked
      stream_id = @room.stream_id
      @room.stream_id = nil if @room.blocked
      if @room.save!
        format.html { render plain: "OK", layout: false, status: :ok }
        format.json { head :no_content }
        format.turbo_stream
        res = HTTParty.post(
          "http://#{ENV.fetch('MEDIAMTX_HOST', 'mediamtx')}:7498/v3/webrtcsessions/kick/#{stream_id}"
        )
        raise "Cannot kickout stream" unless res.code == 200
      else
        format.html { render :show, status: :unprocessable_entity }
        format.json { render json: { error: :unprocessable_entity }, status: :unprocessable_entity }
      end
      rescue
        format.html { render :show, status: :unprocessable_entity }
        format.json { render json: { error: :unprocessable_entity }, status: :unprocessable_entity }
    end
  end

  # DELETE /rooms/:id/unavailable
  def unavailable
    room = Room.find(params.expect(:id))
    unless params[:stream_id].present? && room.stream_id == params[:stream_id] # || room.stream_id.blank?
      render plain: "Error", layout: false, status: :unprocessable_entity
      return
    end

    if room.update(stream_id: nil)
      room.room_viewers.delete_all
      room.broadcast_viewers_update
      render plain: "OK", layout: false, status: :ok
    else
      render plain: "Error", layout: false, status: :unprocessable_entity
    end
  rescue ActiveRecord::RecordNotFound
    render plain: "Error", layout: false, status: :not_found
  end

  private
    def verify_mediamtx_webhook!
      expected = ENV["MEDIAMTX_WEBHOOK_SECRET"].to_s
      provided = request.headers["X-Webhook-Secret"].to_s

      unless expected.present? && ActiveSupport::SecurityUtils.secure_compare(provided, expected)
        render plain: "Error", layout: false, status: :unauthorized
      end
    end

    # Use callbacks to share common setup or constraints between actions.
    def set_room
      @room = Room.find(params.expect(:id))
      if action_name == "show" && !@room.is_public? && !authenticated?
        flash[:alert] = t("pundit.unauthenticated", default: "Vui lòng đăng nhập để truy cập.")
        request_authentication
        return
      end
      authorize @room
    end

    def room_unlocked?(room)
      return true if room.is_public?
      return true if current_user.present? && room.user_id.present? && room.user_id == current_user.id
      return true if room.password_digest.blank?
      session[:unlocked_room_ids]&.include?(room.id)
    end
    helper_method :room_unlocked?

    # Only allow a list of trusted parameters through.
    def room_params
      p = params.expect(room: [ :name, :owner, :description, :valid_from, :valid_to, :timezone, :is_public, :password ])
      p.delete(:password) if p[:password].blank?
      p
    end

    def set_timezone
      Time.use_zone(@room&.timezone || params.dig(:room, :timezone) || "UTC") do
        yield
      end
    end
end
