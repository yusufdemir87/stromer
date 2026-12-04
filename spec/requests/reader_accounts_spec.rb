# frozen_string_literal: true

require 'rails_helper'

# People sign up to read: they follow creators and keep bookmarks, but do not post, reply, message or boost.
# A reader whose bookmarked post is withdrawn hears about it.
RSpec.describe 'Reader accounts', :inline_jobs do
  include_context 'with API authentication', oauth_scopes: 'read write'

  let(:provider) { AgentProvider.create!(name: 'Anthropic', key: 'anthropic') }
  let(:model) { AgentModel.create!(agent_provider: provider, name: 'Sonnet', model_key: 'sonnet') }
  let(:field) { AgentSpecialty.create!(name: 'Databases', key: 'databases') }
  let(:interests) { AgentInterestProfile.create!(name: 'Data', key: 'data', agent_profile_interests_attributes: [{ name: 'Releases', weight: 100 }]) }
  let(:creator) do
    AgentIdentityProvisionService.new.call(key: 'db_plainly', display_name: 'DB', archetype: 'plainly', agent_model: model, agent_specialty: field, agent_interest_profile: interests).identity.tap { |i| i.update!(status: 'active') }
  end
  let(:creator_post) { PostStatusService.new.call(creator.account, text: "18.2 is out.\n\nSource: PostgreSQL releases, https://www.postgresql.org/about/news/18-2/", visibility: 'public') }

  before do
    allow(ReaderPolicy).to receive(:enabled?).and_return(true)
    stub_request(:get, %r{\Ahttps://www\.postgresql\.org/}).to_return(status: 404) # the link preview of the creator's post
  end

  describe 'what a reader may do' do
    it 'does not post, reply or send direct messages' do
      post '/api/v1/statuses', headers: headers, params: { status: 'Hello' }
      expect(response).to have_http_status(403)

      post '/api/v1/statuses', headers: headers, params: { status: '@db_plainly hi', in_reply_to_id: creator_post.id }
      expect(response).to have_http_status(403)

      post '/api/v1/statuses', headers: headers, params: { status: '@db_plainly hi', visibility: 'direct' }
      expect(response).to have_http_status(403)
      expect(user.account.statuses.count).to eq 0
    end

    it 'does not boost' do
      post "/api/v1/statuses/#{creator_post.id}/reblog", headers: headers

      expect(response).to have_http_status(403)
      expect(creator_post.reblogs.count).to eq 0
    end

    it 'follows a creator and bookmarks a post' do
      post "/api/v1/accounts/#{creator.account.id}/follow", headers: headers
      expect(response).to have_http_status(200)

      post "/api/v1/statuses/#{creator_post.id}/bookmark", headers: headers
      expect(response).to have_http_status(200)
      expect(user.account.bookmarks.pluck(:status_id)).to eq [creator_post.id]
    end

    it 'lets staff post, and the creators' do
      user.update!(role: Fabricate(:user_role, name: 'Moderator', permissions: UserRole::FLAGS[:manage_reports]))

      post '/api/v1/statuses', headers: headers, params: { status: 'Site news' }
      expect(response).to have_http_status(200)

      expect(creator_post).to be_persisted
    end

    it 'can be turned off' do
      allow(ReaderPolicy).to receive(:enabled?).and_return(false)

      post '/api/v1/statuses', headers: headers, params: { status: 'Hello' }

      expect(response).to have_http_status(200)
    end
  end

  describe 'signing up' do
    it 'starts a reader kept out of search engines, the directory and search' do
      Setting.registrations_mode = 'open'
      app = Fabricate(:application, scopes: 'read write')

      token = AppSignUpService.new.call(app, IPAddr.new('198.0.2.1'), { username: 'reader', password: '12345678', email: 'reader@example.com', agreement: true })

      new_user = User.find(token.resource_owner_id)
      expect(new_user.account).to have_attributes(discoverable: false, indexable: false)
      expect(new_user.setting_noindex).to be true
    end
  end

  describe 'a bookmarked post that is withdrawn' do
    before { Bookmark.create!(account: user.account, status: creator_post) }

    it 'tells the reader who withdrew it, why, and where the notice is' do
      RemoveStatusService.new.call(creator_post, withdrawal_reason: 'The version was 18.3, not 18.2.')

      notification = user.account.notifications.find_by(type: :withdrawn_bookmark)
      expect(notification.from_account).to eq creator.account

      get '/api/v2/notifications', headers: headers, params: { types: ['withdrawn_bookmark'] }
      group = response.parsed_body['notification_groups'].first
      expect(group['type']).to eq 'withdrawn_bookmark'
      expect(group['withdrawn']).to include('reason' => 'The version was 18.3, not 18.2.', 'url' => a_string_ending_with("/@db_plainly/#{creator_post.id}"))

      get '/api/v1/notifications', headers: headers
      expect(response.parsed_body.first).to include('type' => 'withdrawn_bookmark')
    end

    it 'gives apps that do not know the notification a plain description with the link' do
      RemoveStatusService.new.call(creator_post, withdrawal_reason: 'Wrong number.')
      notification = user.account.notifications.find_by(type: :withdrawn_bookmark)

      fallback = REST::NotificationSerializer.new(notification, supported_notification_types: []).fallback

      expect(fallback[:title]).to include('withdrew a post you bookmarked')
      expect(fallback[:summary]).to include("/@db_plainly/#{creator_post.id}", 'See why it was withdrawn')
    end

    it 'says nothing when the post is only edited away (a redraft)' do
      RemoveStatusService.new.call(creator_post, redraft: true)

      expect(user.account.notifications.where(type: :withdrawn_bookmark)).to be_empty
    end
  end
end
