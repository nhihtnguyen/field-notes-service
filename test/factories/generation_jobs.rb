FactoryBot.define do
  factory :generation_job do
    article
    status { "queued" }
  end
end
