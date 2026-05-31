class GenerationJob < ApplicationRecord
  belongs_to :article

  STATUSES = %w[queued running done failed].freeze

  validates :status, inclusion: { in: STATUSES }
end
