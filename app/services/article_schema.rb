# Tool schema passed to Anthropic's structured-output (tool_choice: force) API.
# Matches the CLAUDE.md §8 data model + data.js contract.
# Claims are embedded inline in each section; the job extracts them into the claims table.
module ArticleSchema
  CLAIM = {
    type: "object",
    description: "A single factual claim with its verbatim source",
    properties: {
      claim_text:     { type: "string", description: "One-sentence clean restatement shown to the editor" },
      source_excerpt: { type: "string", description: "VERBATIM text copied word-for-word from the notes — must appear exactly as written" },
      confidence:     { type: "string", enum: %w[high low unsupported],
                        description: "high=well-supported, low=uncertain/contradicted, unsupported=no verbatim source found" }
    },
    required: %w[claim_text source_excerpt confidence]
  }.freeze

  SECTION = {
    type: "object",
    properties: {
      heading: { type: "string" },
      body:    { type: "string", description: "1-2 short reader-facing paragraphs" },
      image:   { type: "string", description: "Descriptive label for image placeholder, e.g. 'Orangutan at Camp Leakey feeding station'" },
      claims:  { type: "array", items: CLAIM }
    },
    required: %w[heading body claims]
  }.freeze

  TOOL = {
    name: "generate_article",
    description: "Generate a structured Seek Sophie destination guide from research notes",
    input_schema: {
      type: "object",
      properties: {
        kicker:           { type: "string", description: "e.g. 'Field Notes · Indonesia'" },
        title:            { type: "string" },
        subtitle:         { type: "string" },
        hero:             { type: "string", description: "Label for hero image placeholder, e.g. '⊞ Hero — Tanjung Puting at dawn'" },
        seo_title:        { type: "string", description: "Under 60 chars" },
        meta_description: { type: "string", description: "Under 160 chars" },
        intro: {
          type: "object",
          properties: {
            body:   { type: "string", description: "Short hook, 2-3 sentences" },
            claims: { type: "array", items: CLAIM }
          },
          required: %w[body claims]
        },
        groups: {
          type: "array",
          description: "Exactly three groups in order: The Basics, Top Things to Do, Planning Your Trip",
          items: {
            type: "object",
            properties: {
              name:     { type: "string", enum: ["The Basics", "Top Things to Do", "Planning Your Trip"] },
              sections: { type: "array", items: SECTION, description: "2-5 cards per group" }
            },
            required: %w[name sections]
          },
          minItems: 3,
          maxItems: 3
        },
        best_for: { type: "array", items: { type: "string" }, description: "4-6 short audience descriptors" },
        not_for:  { type: "array", items: { type: "string" }, description: "3-4 short exclusions" },
        ethics: {
          type: "object",
          description: "Responsible-travel / ethics note",
          properties: {
            body:   { type: "string" },
            claims: { type: "array", items: CLAIM }
          },
          required: %w[body claims]
        },
        key_facts: {
          type: "array",
          description: "6-8 facts (location, gateway, best season, currency, etc.)",
          items: {
            type: "object",
            properties: {
              k:     { type: "string", description: "Short label, e.g. 'Best Season'" },
              v:     { type: "string", description: "Value" },
              claim: CLAIM
            },
            required: %w[k v]
          }
        },
        faqs: {
          type: "array",
          description: "Reader-facing questions only — NOT staff TODOs, operator scrutiny, or author uncertainty",
          items: {
            type: "object",
            properties: {
              q: { type: "string" },
              a: { type: "string", description: "Concise answer from the notes" }
            },
            required: %w[q a]
          }
        },
        uncertain_claims: {
          type: "array",
          description: "Contradictions and sensitive/political content that must not be silently published",
          items: {
            type: "object",
            properties: {
              field:  { type: "string", description: "Which article field this concerns, e.g. 'groups.1.sections.0'" },
              issue:  { type: "string", enum: %w[contradiction needs_review] },
              values: { type: "array", items: { type: "string" },
                        description: "Conflicting values (for contradictions) or sensitive passages (for needs_review)" },
              note:   { type: "string" }
            },
            required: %w[field issue values]
          }
        }
      },
      required: %w[kicker title subtitle hero seo_title meta_description intro groups best_for not_for ethics key_facts faqs uncertain_claims]
    }
  }.freeze
end
