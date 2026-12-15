class CreateRoomViewers < ActiveRecord::Migration[8.1]
  def change
    create_table :room_viewers do |t|
      t.references :room, null: false, foreign_key: true
      t.references :user, null: true, foreign_key: true
      t.string :viewer_token, null: false

      t.timestamps
    end

    add_index :room_viewers, [ :room_id, :viewer_token ], unique: true
    add_index :room_viewers, :updated_at
  end
end
