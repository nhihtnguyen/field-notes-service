class Article < ApplicationRecord
  belongs_to :document
  has_many :claims, dependent: :destroy
  has_many :generation_jobs, dependent: :destroy

  STATUSES = %w[draft review published].freeze

  validates :status, inclusion: { in: STATUSES }

  def flag_count
    claims.where.not(confidence: "high").count
  end
end
