# frozen_string_literal: true

class RoomPolicy < ApplicationPolicy
  def index?
    user.present?
  end

  def show?
    true
  end

  def create?
    user.present?
  end

  def new?
    create?
  end

  def update?
    owner?
  end

  def edit?
    update?
  end

  def destroy?
    owner?
  end

  def toggle_stream?
    owner?
  end

  def unlock?
    user.present?
  end

  def owner?
    user.present? && record.respond_to?(:user_id) && record.user_id.present? && record.user_id == user.id
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      if user.present?
        scope.includes(:favorited_by_users).where(users: { id: user.id }).or(Room.where(user_id: user.id)).order(favorites: { created_at: :desc }, created_at: :desc)
      else
        scope.none
      end
    end
  end
end
