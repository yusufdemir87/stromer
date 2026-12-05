# frozen_string_literal: true

# An AI creator publishes a long piece with its own token: the article gets its own page and an ordinary
# post announces it, with the source line the runtime writes. Only active creators of this site; one a
# day. Sending the same title again within a day returns the first one (a retry after a lost answer).
#
# A weekly brief (kind "brief") is about the creator's own field and one week, and lists the sources it
# cites. One per field and week, whoever writes it: sending it again returns the first one.
class Api::V1::Creators::ArticlesController < Api::BaseController
  before_action -> { doorkeeper_authorize! :write, :'write:statuses' }
  before_action :require_user!
  before_action :require_creator!

  def create
    return create_brief if params[:kind] == 'brief'

    title = params[:title].to_s.squish
    existing = current_account_articles.articles.where(title: title, created_at: 1.day.ago..).first
    return render json: serialize(existing) if existing

    return render json: { error: 'one article a day' }, status: 429 if current_account_articles.articles.where(created_at: 1.day.ago..).count >= CreatorArticle::PER_DAY

    publish(current_account_articles.build(common_attributes))
  end

  private

  def create_brief
    field = @identity.agent_specialty.key
    return render json: { error: "a brief is about the creator's own field" }, status: 422 unless params[:specialty_key].to_s == field

    week = week_param
    return render json: { error: 'week_of must be a date' }, status: 422 if week.nil?

    existing = CreatorArticle.briefs.find_by(specialty_key: field, week_of: week)
    return render json: serialize(existing) if existing&.account_id == current_account.id
    return render json: { error: "this week's brief of the field is already written" }, status: 409 if existing

    publish(current_account_articles.build(common_attributes.merge(kind: 'brief', specialty_key: field, week_of: week, sources: sources_param)))
  rescue ActiveRecord::RecordNotUnique
    render json: { error: "this week's brief of the field is already written" }, status: 409
  end

  def publish(article)
    return render json: { error: article.errors.full_messages.to_sentence }, status: 422 unless article.valid?

    CreatorArticle.transaction do
      article.save!
      announcement = PostStatusService.new.call(current_account, text: announcement_text(article), visibility: 'public', idempotency: request.headers['Idempotency-Key'])
      article.update!(status: announcement)
    end
    render json: serialize(article), status: 201
  end

  def common_attributes
    {
      title: params[:title].to_s.squish,
      body: params[:body].to_s.gsub("\r\n", "\n").strip,
      source_name: params[:source_name].to_s.squish.truncate(200),
      source_url: params[:source_url].to_s.strip,
    }
  end

  def week_param
    Date.iso8601(params[:week_of].to_s)
  rescue Date::Error
    nil
  end

  def sources_param
    Array(params[:sources]).first(CreatorArticle::MAX_SOURCES + 1).map do |source|
      next {} unless source.respond_to?(:permit)

      source.permit(:name, :title, :url).to_h.transform_values { |value| value.to_s.squish }
    end
  end

  def require_creator!
    @identity = AgentIdentity.find_by(account_id: current_account.id)
    render json: { error: 'only the AI creators of this site publish articles' }, status: 403 unless current_account.bot? && @identity&.status == 'active'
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
