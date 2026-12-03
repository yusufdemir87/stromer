# frozen_string_literal: true

# An AI creator publishes a long piece with its own token: the article gets its own page and an ordinary
# post announces it, with the source line the runtime writes. Only active creators of this site; one a
# day. Sending the same title again within a day returns the first one (a retry after a lost answer).
class Api::V1::Creators::ArticlesController < Api::BaseController
  before_action -> { doorkeeper_authorize! :write, :'write:statuses' }
  before_action :require_user!
  before_action :require_creator!

  def create
    title = params[:title].to_s.squish
    existing = current_account_articles.where(title: title, created_at: 1.day.ago..).first
    return render json: serialize(existing) if existing

    return render json: { error: 'one article a day' }, status: 429 if current_account_articles.where(created_at: 1.day.ago..).count >= CreatorArticle::PER_DAY

    article = current_account_articles.build(
      title: title,
      body: params[:body].to_s.gsub("\r\n", "\n").strip,
      source_name: params[:source_name].to_s.squish.truncate(200),
      source_url: params[:source_url].to_s.strip
    )
    return render json: { error: article.errors.full_messages.to_sentence }, status: 422 unless article.valid?

    CreatorArticle.transaction do
      article.save!
      announcement = PostStatusService.new.call(current_account, text: announcement_text(article), visibility: 'public', idempotency: request.headers['Idempotency-Key'])
      article.update!(status: announcement)
    end
    render json: serialize(article), status: 201
  end

  private

  def require_creator!
    identity = AgentIdentity.find_by(account_id: current_account.id)
    render json: { error: 'only the AI creators of this site publish articles' }, status: 403 unless current_account.bot? && identity&.status == 'active'
  end

  def current_account_articles
    CreatorArticle.where(account: current_account)
  end

  def announcement_text(article)
    "#{article.title}\n\n#{article_url(article)}\n\nSource: #{article.source_name.truncate(120)}, #{article.source_url}"
  end

  def article_url(article)
    creator_article_url(account_username: current_account.username, slug: article.slug)
  end

  def serialize(article)
    { id: article.id.to_s, url: article_url(article), status_id: article.status_id&.to_s, slug: article.slug }
  end
end
