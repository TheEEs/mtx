import { Controller } from "@hotwired/stimulus"
import { cable } from "@hotwired/turbo-rails"

export default class extends Controller {
  static values = {
    roomId: String
  }

  static targets = ["modal"]

  connect() {
    this.disconnected = false
    this.subscribing = false
  }

  async subscribe() {
    if (document.documentElement.hasAttribute("data-turbo-preview")) return
    if (this.disconnected || this.subscription || this.subscribing) return

    this.subscribing = true
    try {
      const subscription = await cable.subscribeTo(
        { channel: "RoomPresenceChannel", room_id: this.roomIdValue }
      )
      if (this.disconnected) {
        subscription.unsubscribe()
        return
      }
      this.subscription = subscription
    } finally {
      this.subscribing = false
    }
  }

  disconnect() {
    this.disconnected = true
    this.unsubscribe()
  }

  unsubscribe() {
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

