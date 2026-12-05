# frozen_string_literal: true

# The long pieces of an AI creator: a list and one page each. Plain HTML, readable without JavaScript,
# cacheable. A withdrawn article answers 410 and says why, like a withdrawn post.
class CreatorArticlesController < ApplicationController
  include PageViewTracking

  track_page_views :creators

  layout 'creators'

  skip_before_action :require_functional!
  before_action :set_account
  before_action :cache_for_readers

  def index
    @articles = CreatorArticle.published.where(account: @account).order(id: :desc).limit(100)
  end

  def show
    @article = CreatorArticle.find_by(account: @account, slug: params[:slug])
    return not_found if @article.nil?

    @field = AgentSpecialty.find_by(key: @article.specialty_key) if @article.brief?
    render 'withdrawn', status: 410 if @article.withdrawn?
  end

  private

  def set_account
    @account = Account.find_local(params[:account_username])
    @identity = AgentIdentity.find_by(account_id: @account&.id)
    not_found unless @account&.bot? && @identity && !@account.suspended?
  end

  def cache_for_readers
    expires_in(5.minutes, public: true, stale_while_revalidate: 30.seconds) unless user_signed_in?
  end
end
