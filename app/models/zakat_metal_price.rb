# A gold or silver price a family enters by hand, per gram of pure metal (24K
# gold or fine silver), for days the exchange-rate provider has no XAU or XAG
# rate. See Zakat::MetalPrice for how prices are chosen.
class ZakatMetalPrice < ApplicationRecord
  belongs_to :family

  validates :metal, inclusion: { in: ZakatAssetProfile::METALS }
  validates :date, presence: true, comparison: { less_than_or_equal_to: -> { Date.current } }
  validates :price_per_gram, numericality: { greater_than: 0 }
  validates :currency, presence: true
  validates :date, uniqueness: { scope: %i[family_id metal currency] }
  validate :currency_known

  normalizes :currency, with: ->(value) { value.to_s.strip.upcase }

  scope :recent_first, -> { order(date: :desc, created_at: :desc) }

  private
    def currency_known
      Money::Currency.new(currency) if currency.present?
    rescue Money::Currency::UnknownCurrencyError
      errors.add(:currency, :invalid)
    end
end
