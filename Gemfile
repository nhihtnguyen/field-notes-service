source "https://rubygems.org"

gem "rails", "~> 8.1.3"
gem "pg", "~> 1.1"
gem "puma", ">= 5.0"

# Background jobs — Sidekiq + Redis per CLAUDE.md §7
gem "sidekiq", "~> 7.0"

# Env var management
gem "dotenv-rails"

# CORS for Vite/React frontend
gem "rack-cors"

# Per-IP upload rate limiting
gem "rack-attack"

# Redis client — used by both Sidekiq and Rails.cache
gem "redis", "~> 5.0"

# Anthropic Claude API — structured generation (Phase 4)
gem "anthropic"

# Docx parsing — rubyzip unpacks the docx container; nokogiri is transitive (Phase 2)
gem "rubyzip", "~> 3.4", require: "zip"

gem "tzinfo-data", platforms: %i[ windows jruby ]
gem "bootsnap", require: false
gem "kamal", require: false
gem "thruster", require: false

group :development, :test do
  gem "debug", platforms: %i[ mri windows ], require: "debug/prelude"
  gem "bundler-audit", require: false
  gem "brakeman", require: false
  gem "rubocop-rails-omakase", require: false
  gem "factory_bot_rails"
end
