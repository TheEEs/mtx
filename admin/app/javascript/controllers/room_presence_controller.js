import { Controller } from "@hotwired/stimulus"
import { cable } from "@hotwired/turbo-rails"

export default class extends Controller {
  static values = {
    roomId: String
  }

  static targets = ["modal"]

  async connect() {
    this.subscription = await cable.subscribeTo(
      { channel: "RoomPresenceChannel", room_id: this.roomIdValue }
    )
  }

  disconnect() {
    if (this.subscription) {
      this.subscription.unsubscribe()
      this.subscription = null
    }
  }

  openModal() {
    if (this.hasModalTarget) {
      this.modalTarget.showModal()
    }
  }

  closeModal() {
    if (this.hasModalTarget) {
      this.modalTarget.close()
    }
  }
}

