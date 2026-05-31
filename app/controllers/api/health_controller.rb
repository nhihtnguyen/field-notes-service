module Api
  class HealthController < ApplicationController
    def show
      render json: { status: "ok", version: "1.0.0", time: Time.current.iso8601 }
    end
  end
end
