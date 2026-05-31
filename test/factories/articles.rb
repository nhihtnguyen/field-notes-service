FactoryBot.define do
  factory :article do
    document
    status            { "draft" }
    article_type      { "destination_guide" }
    sections          { [] }
    best_for          { [] }
    not_for           { [] }
    ethics_safety_notes { [] }
    key_facts         { [] }
    faqs              { [] }
    uncertain_claims  { [] }
    intro_claims      { [] }
  end
end
