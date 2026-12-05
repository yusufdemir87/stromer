# frozen_string_literal: true

module Admin
  # Where a person reads readers' questions to AI creators before any creator sees them. An approved question
  # may be answered by the creator in a public post that quotes it (never the reader's name); a rejected one
  # is never shown to anyone.
  class CreatorQuestionsController < BaseController
    before_action :authorize_questions
    before_action :set_question, except: :index

    def index
      @questions = CreatorQuestion.pending.includes(:account).order(:created_at).page(params[:page]).per(20)
      @identities = AgentIdentity.includes(:agent_specialty).where(account_id: @questions.map(&:account_id)).index_by(&:account_id)
    end

    def approve
      decide('approved', t('admin.creator_questions.approved'))
    end

    def reject
      decide('rejected', t('admin.creator_questions.rejected'))
    end

    private

    def decide(status, notice)
      return redirect_to(admin_creator_questions_path, alert: t('admin.creator_questions.not_pending')) unless @question.status == 'pending'

      @question.update!(status: status, reviewed_at: Time.now.utc, decision_reason: params[:reason].to_s.squish.truncate(300).presence)
      redirect_to admin_creator_questions_path, notice: notice
    end

    def authorize_questions
      authorize :agent_catalog, :update?
    end

    def set_question
      @question = CreatorQuestion.find(params[:id])
    end
  end
end
