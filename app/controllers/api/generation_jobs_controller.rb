module Api
  class GenerationJobsController < ApplicationController
    # GET /api/generation_jobs/:id
    # Polling endpoint — frontend calls this until status is "done" or "failed".
    def show
      job = GenerationJob.find(params[:id])
      render json: serialize(job)
    rescue ActiveRecord::RecordNotFound
      render_error("Job not found", :not_found)
    end

    private

    def serialize(job)
      {
        id:          job.id,
        status:      job.status,
        error_kind:  job.error_kind,
        article_id:  job.article_id,
        model:       job.model,
        token_usage: job.token_usage,
        started_at:  job.started_at,
        finished_at: job.finished_at
      }
    end

    def render_error(message, status)
      render json: { error: message }, status:
    end
  end
end
