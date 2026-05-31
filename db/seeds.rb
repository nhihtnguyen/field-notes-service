# Idempotent seed — skips if articles already exist.
# Provides a ready-to-browse article so the editor UI works without running the LLM.
# Replace with the real Tanjung Puting .docx upload once ANTHROPIC_API_KEY is set.

return if Article.count > 0

puts "Seeding sample Komodo article..."

RAW_TEXT = <<~TEXT.strip
  Getting to Komodo: fly into Labuan Bajo, a 1-hour flight from Bali or 2 hours from Jakarta. From the harbour, everything continues by boat — either a full-day trip or a 2–3-night liveaboard.

  Best time to visit: dry season April to December brings calm seas and reliable wildlife sightings. July and August are the busiest months. Green season (January–February) is quieter and cheaper, though seas get rougher.

  Manta ray sightings supposedly peak December to February in the wetter months — check local operators.

  Komodo dragons live on Komodo and Rinca islands. Rangers always accompany visitors and carry a forked stick. Rinca is closer to Labuan Bajo and tends to deliver more dragon sightings.

  Pink Beach (Pantai Merah) gets its blush from red coral fragments in the sand. The snorkelling is excellent — but currents can run strong, so stay close to your boat and never drift.

  Padar Island viewpoint is the park's signature photograph. Short but steep hike of about 30–45 minutes. Do it at sunrise before crowds and heat arrive. Bring water.

  Park fees changed significantly in 2022. Estimate 150,000–300,000 IDR plus separate ranger and boat fees. Confirm current rates before you travel.

  Bring cash in rupiah — ATMs are essentially limited to Labuan Bajo and cards rarely work once you are on the water.

  Ethics: keep at least 5 metres from the dragons, never touch or feed them, follow your ranger. In the water, use reef-safe sunscreen only, never stand on coral, and carry out every scrap of plastic.
TEXT

doc = Document.create!(filename: "komodo_research_notes.docx", raw_text: RAW_TEXT, status: "ready")

article = doc.create_article!(
  status:           "draft",
  kicker:           "Field Notes · Indonesia",
  title:            "Komodo National Park",
  subtitle:         "Dragons, pink sand and some of Asia's wildest water — done the right way.",
  hero:             "⊞ Hero — Padar Island three-bay viewpoint",
  seo_title:        "Komodo National Park: Everything You Need to Know",
  meta_description: "Complete guide to Komodo — dragons, pink beaches, snorkelling and trip planning.",
  intro_body:       "Spread across a scatter of islands in eastern Indonesia, Komodo National Park is best known for its prehistoric residents — but the real draw is everything around them: technicolour reefs, blush-pink beaches and ridgelines that fold into the sea. It rewards travellers who move slowly and tread lightly.",
  sections: [
    { "name" => "The Basics", "sections" => [
        { "heading" => "Getting There",  "body" => "Almost every trip starts in Labuan Bajo on Flores — a short flight from Bali or Jakarta. From the harbour, everything happens by boat: a full-day trip or a two-to-three-night liveaboard that reaches the quieter outer islands." },
        { "heading" => "When to Go",     "body" => "The dry season, April to December, brings calm seas and reliable sightings, with July and August the busiest. The green season is quieter and cheaper, though seas get rougher. Manta sightings are said to peak in those wetter months." }
      ]
    },
    { "name" => "Top Things to Do", "sections" => [
        { "heading" => "Meet the Komodo Dragons", "body" => "You'll find the dragons on Komodo and Rinca islands, always in the company of a ranger. Rinca is closer to Labuan Bajo and tends to deliver more sightings — expect to spot several along the marked loop.", "image" => "Komodo dragon on the Rinca trail" },
        { "heading" => "Snorkel at Pink Beach",   "body" => "Pantai Merah gets its blush from flecks of red coral in the sand. The snorkelling is superb — but currents can run strong here, so stay close to your boat and never drift." },
        { "heading" => "Hike Padar Island",       "body" => "The three-bay viewpoint is the park's signature photo. It's a short but steep climb — do it at sunrise, before the crowds and heat arrive, and carry plenty of water." }
      ]
    },
    { "name" => "Planning Your Trip", "sections" => [
        { "heading" => "Permits & Fees",      "body" => "Expect a park entrance fee around 150,000–300,000 IDR, plus separate ranger and boat charges. Rates have changed often since 2022 — confirm the current figure before you travel." },
        { "heading" => "Money & Essentials",  "body" => "Bring cash in Indonesian rupiah — ATMs are essentially limited to Labuan Bajo and cards rarely work once you're on the water. Pack reef-safe sunscreen, water shoes and motion-sickness tablets." }
      ]
    }
  ],
  best_for:            ["Families with older kids", "Snorkelers and divers", "Wildlife photographers", "Adventure-first travellers"],
  not_for:             ["Luxury-only travellers — facilities are basic", "Limited-mobility travellers (boats, steps, heat)", "Anyone hoping to avoid early starts"],
  ethics_safety_notes: [{ "body" => "Keep at least five metres from the dragons, never touch or feed them, and always follow your ranger. In the water, use only reef-safe sunscreen, never stand on coral, and carry out every scrap of plastic. Manta rays and turtles are protected species." }],
  key_facts: [
    { "k" => "Location",    "v" => "Flores, East Nusa Tenggara" },
    { "k" => "Gateway",     "v" => "Labuan Bajo (LBJ)" },
    { "k" => "Best Season", "v" => "April – December" },
    { "k" => "Currency",    "v" => "Indonesian Rupiah (cash only)" },
    { "k" => "Park Fee",    "v" => "~150–300k IDR (confirm locally)" }
  ],
  faqs: [
    { "q" => "Is it safe to visit?",                "a" => "Yes, with a licensed guide. Dragons are wild animals — ranger guidance and distance are essential, and seas can be choppy in green season." },
    { "q" => "Can you see the dragons in the wild?","a" => "Always — sightings happen on guided ranger loops on Komodo and Rinca, never in enclosures." },
    { "q" => "How many days do you need?",          "a" => "A day trip covers the highlights; two to three nights on a liveaboard reaches the quieter outer reefs and viewpoints." }
  ],
  uncertain_claims: []
)

article.generation_jobs.create!(status: "done", model: "seed", finished_at: Time.current)

# Create claims so the provenance panel has data
claim_data = [
  { field: "intro",                   text: "Fly into Labuan Bajo, everything by boat",         excerpt: "Getting to Komodo: fly into Labuan Bajo, a 1-hour flight from Bali or 2 hours from Jakarta.",                  conf: "high" },
  { field: "groups.0.sections.0",     text: "1-hour flight from Bali",                          excerpt: "Getting to Komodo: fly into Labuan Bajo, a 1-hour flight from Bali or 2 hours from Jakarta.",                  conf: "high" },
  { field: "groups.0.sections.1",     text: "Dry season April to December",                     excerpt: "Best time to visit: dry season April to December brings calm seas and reliable wildlife sightings.",             conf: "high" },
  { field: "groups.0.sections.1",     text: "Manta ray peak December–February",                 excerpt: "Manta ray sightings supposedly peak December to February in the wetter months — check local operators.",        conf: "low"  },
  { field: "groups.1.sections.0",     text: "Rangers always accompany visitors",                 excerpt: "Rangers always accompany visitors and carry a forked stick.",                                                    conf: "high" },
  { field: "groups.1.sections.1",     text: "Currents can run strong at Pink Beach",            excerpt: "but currents can run strong, so stay close to your boat and never drift.",                                      conf: "high" },
  { field: "groups.2.sections.0",     text: "Park fee 150–300k IDR",                            excerpt: "Estimate 150,000–300,000 IDR plus separate ranger and boat fees.",                                              conf: "low"  },
  { field: "groups.2.sections.1",     text: "ATMs only in Labuan Bajo",                         excerpt: "Bring cash in rupiah — ATMs are essentially limited to Labuan Bajo and cards rarely work once you are on the water.", conf: "high" },
  { field: "ethics",                  text: "Keep 5m from dragons, reef-safe sunscreen",        excerpt: "keep at least 5 metres from the dragons, never touch or feed them, follow your ranger",                        conf: "high" },
  { field: "key_facts.2",             text: "Best season April–December",                       excerpt: "Best time to visit: dry season April to December brings calm seas and reliable wildlife sightings.",             conf: "high" },
  { field: "key_facts.4",             text: "Park fee ~150–300k IDR",                           excerpt: "Estimate 150,000–300,000 IDR plus separate ranger and boat fees.",                                              conf: "low"  },
]

claim_data.each do |cd|
  offset_start = RAW_TEXT.index(cd[:excerpt])
  next unless offset_start

  article.claims.create!(
    field_ref:           cd[:field],
    claim_text:          cd[:text],
    source_excerpt:      cd[:excerpt],
    confidence:          cd[:conf],
    source_offset_start: offset_start,
    source_offset_end:   offset_start + cd[:excerpt].length - 1
  )
end

puts "Seeded: Document ##{doc.id}, Article ##{article.id}, #{article.claims.count} claims."
