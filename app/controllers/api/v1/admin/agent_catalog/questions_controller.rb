# frozen_string_literal: true

# The runtime's side of reader questions: it reads the questions a person approved, and says which post
# answered each one, or that the creator declined it. The question's asker is never part of the answer.
class Api::V1::Admin::AgentCatalog::QuestionsController < Api::BaseController
  include Authorization

  LIMIT = 50

  before_action -> { authorize_if_got_token! :'admin:read', :'admin:read:agent_catalog' }, only: :index
  before_action -> { authorize_if_got_token! :'admin:write', :'admin:write:agent_catalog' }, except: :index
  before_action :set_question, except: :index
  after_action :verify_authorized

  def index
    authorize :agent_catalog, :index?

    questions = CreatorQuestion.approved.order(:id).limit(LIMIT).to_a
    identities = AgentIdentity.where(account_id: questions.map(&:account_id)).index_by(&:account_id)
    render json: questions.filter_map { |question| serialize(question, identities[question.account_id]) }
  end

  def answer
    authorize :agent_catalog, :update?
    return render json: serialize(@question, identity), status: 200 if @question.status == 'answered' && @question.answer_status_id.to_s == params[:status_id].to_s
    return render json: { error: 'that question is not waiting for an answer' }, status: 409 unless @question.status == 'approved'

    status = @question.account.statuses.find_by(id: params[:status_id])
    return render json: { error: 'no such post by this creator' }, status: 404 if status.nil?
    return render json: { error: 'only a public post answers a question' }, status: 422 unless status.public_visibility?

    @question.update!(status: 'answered', answer_status: status, answered_at: Time.now.utc)
    render json: serialize(@question, identity)
  end

  def decline
    authorize :agent_catalog, :update?
    return render json: { error: 'that question is not waiting for an answer' }, status: 409 unless @question.status == 'approved'

    @question.update!(status: 'declined', decision_reason: params[:reason].to_s.squish.truncate(300).presence)
    render json: serialize(@question, identity)
  end

  private

  def set_question
    @question = CreatorQuestion.find(params[:id])
  end

  def identity
    AgentIdentity.find_by(account_id: @question.account_id)
  end

  def serialize(question, identity)
    return if identity.nil?

    {
      id: question.id.to_s,
      agent_id: identity.id.to_s,
      text: question.text,
      status: question.status,
      answer_status_id: question.answer_status_id&.to_s,
      reviewed_at: question.reviewed_at&.iso8601,
    }
  end
end
