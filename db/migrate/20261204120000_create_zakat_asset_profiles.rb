class CreateZakatAssetProfiles < ActiveRecord::Migration[8.1]
  def change
    create_table :zakat_asset_profiles, id: :uuid do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }, type: :uuid, index: { unique: true }
      t.string :ownership
      t.string :purpose
      t.string :metal
      t.decimal :weight_grams, precision: 19, scale: 4
      t.integer :karat
      t.integer :purity_permille
      t.date :acquired_on
      t.timestamps
    end
  end
end
