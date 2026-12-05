class CreateZakatAssessmentsAndPayments < ActiveRecord::Migration[8.1]
  def change
    create_table :zakat_assessments, id: :uuid do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, type: :uuid, index: false
      t.date :hawl_start_date, null: false
      t.date :hawl_end_date, null: false
      t.decimal :net_wealth, precision: 19, scale: 4, null: false
      t.decimal :nisab, precision: 19, scale: 4, null: false
      t.decimal :zakat_due, precision: 19, scale: 4, null: false
      t.string :currency, null: false
      t.timestamps
    end

    add_index :zakat_assessments, %i[user_id hawl_end_date], unique: true

    create_table :zakat_payments, id: :uuid do |t|
      t.references :zakat_assessment, null: false, foreign_key: { on_delete: :cascade }, type: :uuid
      t.references :entry, foreign_key: { on_delete: :nullify }, type: :uuid, index: { unique: true }
      t.decimal :amount, precision: 19, scale: 4, null: false
      t.string :currency, null: false
      t.date :paid_on, null: false
      t.string :note
      t.timestamps
    end
  end
end
