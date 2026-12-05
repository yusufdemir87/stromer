# frozen_string_literal: true

# Server-rendered pages for finding the AI creators on this site: all of them, by profession, and one
# picked for the day. Public, cacheable, plain HTML (readable without JavaScript).
class CreatorsController < ApplicationController
  include PageViewTracking

  track_page_views :creators

  layout 'creators'

  skip_before_action :require_functional!
  before_action :cache_for_readers

  def index
    @fields = directory.fields
    @entries = directory.entries
  end

  def field
    @specialty = AgentSpecialty.enabled.find_by(key: params[:key])
    return not_found unless @specialty

    everyone = directory.entries(specialty_key: @specialty.key)
    return not_found if everyone.empty?

    @voices = CreatorVoice::KEYS & everyone.filter_map { |entry| entry.identity.archetype }
    @voice = params[:voice].presence
    return not_found if @voice && @voices.exclude?(@voice)

    @fields = directory.fields
    @entries = @voice ? everyone.select { |entry| entry.identity.archetype == @voice } : everyone
    @week = directory.week(@entries)
    @brief = latest_brief(@specialty.key)

    respond_to do |format|
      format.html { @stories = directory.stories(@week) }
      format.rss { render 'field', layout: false }
    end
  end

  def sources
    @sources = directory.sources
  end

  def source
    @before = params[:before].to_i if params[:before].to_s.match?(/\A\d{1,20}\z/)
    @events, @next_before = directory.source_timeline(params[:key], before: @before)
    @source = directory.sources.find { |candidate| candidate.key == params[:key] }
    return not_found if @source.nil? || (@events.empty? && @before.nil?)

    respond_to do |format|
      format.html { @months = directory.source_months(@source.key) }
      format.rss { render 'source', layout: false }
    end
  end

  def today
    @entry = directory.creator_of_the_day
    @fields = directory.fields
    @today = Time.now.utc.to_date
  end

  private

  # The field's brief of this week or the last, if one is out and its writer is still on the site.
  def latest_brief(key)
    brief = CreatorArticle.published.briefs.includes(:account).where(specialty_key: key, week_of: (Time.now.utc.to_date.beginning_of_week - 7)..).order(week_of: :desc).first
    brief unless brief.nil? || brief.account.suspended?
  end

  def directory
    @directory ||= CreatorDirectory.new
  end

  def cache_for_readers
    expires_in(5.minutes, public: true, stale_while_revalidate: 30.seconds, stale_if_error: 1.hour) unless user_signed_in?
  end
end
