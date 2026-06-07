Rack::Attack.cache.store = ActiveSupport::Cache::RedisCacheStore.new(
  url: ENV.fetch("REDIS_URL", "redis://localhost:6379/1")
)

# Max 3 document uploads per IP per day
Rack::Attack.throttle("uploads/ip", limit: 3, period: 1.day) do |req|
  req.ip if req.post? && req.path.start_with?("/api/documents")
end

Rack::Attack.throttled_responder = lambda do |req|
  [
    429,
    { "Content-Type" => "application/json" },
    [{ error: "Rate limit exceeded. Maximum 3 uploads per day per IP." }.to_json]
  ]
end
