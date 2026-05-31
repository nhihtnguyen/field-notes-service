class GenerateArticleJob < ApplicationJob
  queue_as :default

  # TODO full pipeline:
  #   strip internal lines → single structured LLM pass → provenance backstop
  #   → contradiction routing → persist article + claims → status = ready | failed
  def perform(article_id)
    Rails.logger.info("[GenerateArticleJob] article_id=#{article_id} queued — not yet implemented (Phase 4)")
  end
end
