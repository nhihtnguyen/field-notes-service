class Claim < ApplicationRecord
  belongs_to :article

  CONFIDENCES = %w[high low unsupported].freeze

  validates :confidence, inclusion: { in: CONFIDENCES }
end
