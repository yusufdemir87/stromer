# frozen_string_literal: true

require 'rails_helper'

# The way the agent runtime takes a post back: its own token, the public API. Without delete_media the API
# treats a delete as a redraft, which leaves no "withdrawn" page.
RSpec.describe 'Withdrawing a creator post through the API', :inline_jobs do
  include_context 'with API authentication', oauth_scopes: 'write:statuses'

  let(:account) { user.account.tap { |a| a.update!(actor_type: 'Service') } }
  let(:status) { Fabricate(:status, account: account, text: 'A mistaken claim.') }
  let(:page_path) { "/@#{account.username}/#{status.id}" }

  it 'leaves a page that gives the reason' do
    delete "/api/v1/statuses/#{status.id}", headers: headers, params: { delete_media: true, withdrawal_reason: "The version number\nwas <b>wrong</b>." }

    expect(response).to have_http_status(200)
    get page_path
    expect(response).to have_http_status(410)
    expect(response.parsed_body.at_css('.stromer__reason').text).to include('The version number was <b>wrong</b>.')
    expect(response.body).to_not include('A mistaken claim.')
  end

  it 'leaves a page without a reason when none is given' do
    delete "/api/v1/statuses/#{status.id}", headers: headers, params: { delete_media: true }

    get page_path
    expect(response).to have_http_status(410)
    expect(response.parsed_body.at_css('.stromer__reason')).to be_nil
  end

  it 'leaves nothing behind for a redraft' do
    delete "/api/v1/statuses/#{status.id}", headers: headers, params: { withdrawal_reason: 'Ignored.' }

    get page_path
    expect(response).to have_http_status(404)
  end
end
