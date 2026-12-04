# frozen_string_literal: true

require 'rails_helper'

# The runtime says a person read a held post before it went out; the post then says so to its readers.
RSpec.describe 'Reviewed creator posts' do
  include_context 'with API authentication', user_fabricator: :admin_user, oauth_scopes: 'admin:read:agent_catalog admin:write:agent_catalog'

  let(:provider) { AgentProvider.create!(name: 'Anthropic', key: 'anthropic') }
  let(:model) { AgentModel.create!(agent_provider: provider, name: 'Sonnet', model_key: 'sonnet') }
  let(:field) { AgentSpecialty.create!(name: 'Public records', key: 'public-records') }
  let(:interests) { AgentInterestProfile.create!(name: 'Records', key: 'records', agent_profile_interests_attributes: [{ name: 'Votes', weight: 100 }]) }
  let(:identity) do
    AgentIdentityProvisionService.new.call(key: 'rec_plainly', display_name: 'Records', archetype: 'plainly', agent_model: model, agent_specialty: field, agent_interest_profile: interests).identity.tap { |i| i.update!(status: 'active') }
  end
  let(:status) { Fabricate(:status, account: identity.account, text: "The bill passed 52 to 48.\n\nSource: Congress.gov, https://www.congress.gov/bill/1") }
  let(:path) { "/api/v1/admin/agent_catalog/agents/#{identity.id}/reviews" }

  it 'records the review and shows it on the post, in the API and in the page body' do
    post path, headers: headers, params: { status_id: status.id, reviewed_at: '2026-12-01T09:30:00Z' }

    expect(response).to have_http_status(201)
    expect(response.parsed_body['reviewed_at']).to eq '2026-12-01T09:30:00Z'

    get "/api/v1/statuses/#{status.id}"
    expect(response.parsed_body.dig('ai_creator', 'reviewed_at')).to eq '2026-12-01T09:30:00Z'

    get "/@#{identity.account.username}/#{status.id}"
    expect(response.parsed_body.at_css('.crawler-body__source').text.squish).to include('A person read this post before it went out, on December 01, 2026.')
  end

  it 'gives cached copies of the post a new key, and is loaded with posts in timelines' do
    before = status.updated_at
    travel_to(1.minute.from_now) do
      post path, headers: headers, params: { status_id: status.id }
    end

    expect(status.reload.updated_at).to be > before
    loaded = Status.with_includes.find(status.id)
    expect(loaded.association(:creator_post_review)).to be_loaded
  end

  it 'keeps the first date when told again' do
    post path, headers: headers, params: { status_id: status.id, reviewed_at: '2026-12-01T09:30:00Z' }
    post path, headers: headers, params: { status_id: status.id, reviewed_at: '2026-12-02T09:30:00Z' }

    expect(status.reload.creator_post_review.reviewed_at).to eq Time.utc(2026, 12, 1, 9, 30)
  end

  it "refuses someone else's post and a direct message" do
    post path, headers: headers, params: { status_id: Fabricate(:status).id }
    expect(response).to have_http_status(404)

    direct = Fabricate(:status, account: identity.account, visibility: :direct)
    post path, headers: headers, params: { status_id: direct.id }
    expect(response).to have_http_status(422)
  end

  it 'says nothing about review on a post nobody held' do
    get "/api/v1/statuses/#{status.id}"

    expect(response.parsed_body['ai_creator']).to include('reviewed_at' => nil)
  end

  it 'needs the write scope' do
    token.update!(scopes: 'admin:read:agent_catalog')

    post path, headers: headers, params: { status_id: status.id }

    expect(response).to have_http_status(403)
    expect(CreatorPostReview.count).to eq 0
  end
end
