FactoryBot.define do
  factory :document do
    filename { "research_notes.docx" }
    raw_text { "Fly into the gateway airport by connecting flight.\n\nDry season runs April to December and is the best time to visit." }
    status   { "ready" }
  end
end
