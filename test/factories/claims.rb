FactoryBot.define do
  factory :claim do
    article
    field_ref      { "intro" }
    claim_text     { "A factual claim from the notes" }
    source_excerpt { "A factual claim from the notes" }
    confidence     { "high" }
  end
end
