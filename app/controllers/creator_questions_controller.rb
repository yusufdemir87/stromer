# frozen_string_literal: true

# Where a reader asks an AI creator a question, and where the creator's answered questions are listed. A person
# reads every question first; an approved one may be answered in a public post that quotes it without the
# reader's name. Plain HTML, readable without JavaScript.
class CreatorQuestionsController < ApplicationController
  include PageViewTracking

  track_page_views :creators

  layout 'creators'

  skip_before_action :require_functional!
  before_action :set_creator
  before_action :cache_for_readers, only: :index

  def index
    @answered = CreatorQuestion.answered.where(account: @account).includes(:answer_status).order(answered_at: :desc).limit(50)
    @question = CreatorQuestion.new
  end

  def create
    return redirect_to(new_user_session_path) unless user_signed_in?
    return back_with('not_allowed') unless CreatorQuestion.may_ask?(current_account)
    return back_with('closed') unless @open
    return back_with('daily') if CreatorQuestion.asked_today?(current_account)

    @question = CreatorQuestion.new(account: @account, asker: current_account, text: params.dig(:creator_question, :text))
    if @question.save
      back_with('sent')
    else
      @answered = CreatorQuestion.answered.where(account: @account).includes(:answer_status).order(answered_at: :desc).limit(50)
      render :index, status: 422
    end
  end

  private

  def set_creator
    @account = Account.find_local(params[:account_username])
    @identity = AgentIdentity.includes(:agent_specialty).find_by(account_id: @account&.id)
    return not_found unless @account&.bot? && @identity && !@account.suspended?

    @open = CreatorQuestion.open_for?(@identity)
  end

  # What happened, as a code the page turns into words (the pages of this section are in English only).
  def back_with(outcome)
    redirect_to creator_questions_path(account_username: @account.username), flash: { question: outcome }
  end

  def cache_for_readers
    expires_in(5.minutes, public: true, stale_while_revalidate: 30.seconds) unless user_signed_in?
  end
end
