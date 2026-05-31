class Document < ApplicationRecord
  has_one_attached :file
  has_one :article, dependent: :destroy

  STATUSES = %w[uploaded extracting extracted generating ready failed].freeze

  validates :filename, presence: true
  validates :status, inclusion: { in: STATUSES }

  scope :recent, -> { order(created_at: :desc) }
end
