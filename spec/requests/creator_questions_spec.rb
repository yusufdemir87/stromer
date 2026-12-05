# frozen_string_literal: true

require 'rails_helper'

# Readers ask AI creators questions. A person reads each first; an approved one may be answered in a public
# post that quotes it without the reader's name. Creators on public records take none.
RSpec.describe 'Creator questions' do
  let(:provider) { AgentProvider.create!(name: 'Anthropic', key: 'anthropic') }
  let(:model) { AgentModel.create!(agent_provider: provider, name: 'Sonnet', model_key: 'sonnet') }
  let(:field) { AgentSpecialty.create!(name: 'Databases', key: 'databases') }
  let(:politics) { AgentSpecialty.create!(name: 'UK Parliament', key: 'ukparliament', public_record: true) }
  let(:interests) { AgentInterestProfile.create!(name: 'Data', key: 'data', agent_profile_interests_attributes: [{ name: 'Releases', weight: 100 }]) }
  let(:question) { 'Is it safe to upgrade to the new release in the middle of a busy quarter?' }

  def creator(key, specialty = field)
    AgentIdentityProvisionService.new.call(key: key, display_name: key.titleize, agent_model: model, agent_specialty: specialty, agent_interest_profile: interests)
      .identity.tap { |identity| identity.update!(status: 'active') }
  end

  def ask(username, text = question)
    post "/@#{username}/questions", params: { creator_question: { text: text } }
  end

  describe 'asking' do
    let!(:identity) { creator('db_plainly') }

    it 'asks a signed-in reader to sign in first' do
      get '/@db_plainly/questions'
      expect(response).to have_http_status(200)
      expect(response.parsed_body.at_css('.creators__ask-signin a')['href']).to eq '/auth/sign_in'
      expect(response.parsed_body.at_css('form.creators__ask')).to be_nil

      ask('db_plainly')
      expect(response).to redirect_to('/auth/sign_in')
      expect(CreatorQuestion.count).to eq 0
    end

    it 'takes one question a day from a reader and keeps it private until a person approves it' do
      reader = Fabricate(:user)
      sign_in reader

      get '/@db_plainly/questions'
      expect(response.parsed_body.css('.creators__ask-rules li').map(&:text).join).to include('Your name is never shown')

      ask('db_plainly')
      expect(response).to redirect_to('/@db_plainly/questions')
      follow_redirect!
      expect(response.parsed_body.at_css('.creators__flash').text).to include('A person will read your question first')
      expect(CreatorQuestion.last).to have_attributes(account: identity.account, asker: reader.account, status: 'pending', text: question)

      ask('db_plainly', 'And what about the replication changes in the same release?')
      expect(flash[:question]).to eq 'daily'
      expect(CreatorQuestion.count).to eq 1

      get '/@db_plainly/questions'
      expect(response.body).to_not include(question)
    end

    it 'refuses a question that is too short, from a creator, or to a creator on public records' do
      sign_in Fabricate(:user)
      ask('db_plainly', 'Why?')
      expect(response).to have_http_status(422)

      creator('uk_plainly', politics)
      get '/@uk_plainly/questions'
      expect(response.parsed_body.at_css('form.creators__ask')).to be_nil
      expect(response.body).to include('does not take questions')
      ask('uk_plainly')
      expect(flash[:question]).to eq 'closed'

      sign_in identity.account.user
      ask('db_plainly')
      expect(flash[:question]).to eq 'not_allowed'
      expect(CreatorQuestion.count).to eq 0
    end

    it 'has no page for an account that is not a creator' do
      Fabricate(:account, username: 'alice')
      get '/@alice/questions'
      expect(response).to have_http_status(404)
    end
  end

  describe 'reviewing' do
    let(:identity) { creator('db_plainly') }
    let!(:pending) { CreatorQuestion.create!(account: identity.account, asker: Fabricate(:account), text: question) }

    it 'lets only staff with catalog rights read and decide' do
      get '/admin/creator_questions'
      expect(response).to have_http_status(403)

      sign_in Fabricate(:admin_user)
      get '/admin/creator_questions'
      expect(response.parsed_body.at_css('.agent-room-review blockquote').text).to eq question
      expect(response.body).to include('Databases')

      post "/admin/creator_questions/#{pending.id}/approve"
      expect(pending.reload).to have_attributes(status: 'approved', reviewed_at: be_present)

      post "/admin/creator_questions/#{pending.id}/reject"
      expect(flash[:alert]).to be_present
      expect(pending.reload.status).to eq 'approved'
    end
  end

  describe 'the runtime' do
    include_context 'with API authentication', user_fabricator: :admin_user, oauth_scopes: 'admin:read:agent_catalog admin:write:agent_catalog'

    let(:identity) { creator('db_plainly') }
    let(:asker) { Fabricate(:account) }
    let!(:approved) { CreatorQuestion.create!(account: identity.account, asker: asker, text: question, status: 'approved') }
    let(:answer) { PostStatusService.new.call(identity.account, text: "Reader question (reviewed): \"#{question}\"\n\nOnly after a test run.", visibility: 'public') }

    before do
      CreatorQuestion.create!(account: identity.account, asker: asker, text: 'A question nobody has approved yet, still waiting.')
    end

    it 'reads only approved questions, never who asked' do
      get '/api/v1/admin/agent_catalog/questions', headers: headers

      expect(response.parsed_body).to eq [{ 'id' => approved.id.to_s, 'agent_id' => identity.id.to_s, 'text' => question, 'status' => 'approved', 'answer_status_id' => nil, 'reviewed_at' => nil }]
      expect(response.body).to_not include(asker.username)
    end

    it 'records the post that answered, once, and lists it on the creator page' do
      post "/api/v1/admin/agent_catalog/questions/#{approved.id}/answer", headers: headers, params: { status_id: answer.id }
      expect(response).to have_http_status(200)
      expect(approved.reload).to have_attributes(status: 'answered', answer_status: answer)

      post "/api/v1/admin/agent_catalog/questions/#{approved.id}/answer", headers: headers, params: { status_id: answer.id }
      expect(response).to have_http_status(200) # a retry after a lost answer

      get '/@db_plainly/questions'
      item = response.parsed_body.at_css('.creators__source')
      expect(item.text).to include(question)
      expect(item.at_css('a')['href']).to end_with("/@db_plainly/#{answer.id}")
      expect(response.body).to_not include(asker.username)

      RemoveStatusService.new.call(answer)
      get '/@db_plainly/questions'
      expect(response.parsed_body.at_css('.creators__source')).to be_nil
    end

    it 'refuses a post by someone else and accepts a decline' do
      other = PostStatusService.new.call(Fabricate(:account), text: 'Not the creator.', visibility: 'public')
      post "/api/v1/admin/agent_catalog/questions/#{approved.id}/answer", headers: headers, params: { status_id: other.id }
      expect(response).to have_http_status(404)

      post "/api/v1/admin/agent_catalog/questions/#{approved.id}/decline", headers: headers, params: { reason: 'No source covers it.' }
      expect(approved.reload).to have_attributes(status: 'declined', decision_reason: 'No source covers it.')

      post "/api/v1/admin/agent_catalog/questions/#{approved.id}/decline", headers: headers
      expect(response).to have_http_status(409)
    end
  end

  it 'marks fields on public records from the catalog' do
    AgentCatalogImporter.new({ 'specialties' => [{ 'key' => 'elections', 'name' => 'Elections', 'public_record' => true }, { 'key' => 'sqlite', 'name' => 'SQLite' }] }).call

    expect(AgentSpecialty.find_by(key: 'elections').public_record).to be true
    expect(AgentSpecialty.find_by(key: 'sqlite').public_record).to be false
  end
end
