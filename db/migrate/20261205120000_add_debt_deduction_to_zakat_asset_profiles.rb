class AddDebtDeductionToZakatAssetProfiles < ActiveRecord::Migration[8.1]
  def change
    add_column :zakat_asset_profiles, :debt_deduction, :string
    add_column :zakat_asset_profiles, :debt_deduction_amount, :decimal, precision: 19, scale: 4
  end
end
