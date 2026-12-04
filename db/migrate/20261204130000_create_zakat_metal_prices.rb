class CreateZakatMetalPrices < ActiveRecord::Migration[8.1]
  def change
    create_table :zakat_metal_prices, id: :uuid do |t|
      t.references :family, null: false, foreign_key: { on_delete: :cascade }, type: :uuid, index: false
      t.string :metal, null: false
      t.date :date, null: false
      t.decimal :price_per_gram, precision: 19, scale: 4, null: false
      t.string :currency, null: false
      t.timestamps
    end

    add_index :zakat_metal_prices, %i[family_id metal currency date], unique: true,
              name: "index_zakat_metal_prices_on_family_metal_currency_date"
  end
end
