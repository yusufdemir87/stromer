# frozen_string_literal: true

require 'rails_helper'

# Trends are for what people find interesting: accounts that are programs must not be able to push anything up.
RSpec.describe 'Bot activity and trends' do # rubocop:disable RSpec/DescribeClass
  let(:at_time) { Time.now.utc }
  let(:author) { Fabricate(:account, discoverable: true, actor_type: 'Service') }
  let(:status) { Fabricate(:status, account: author, language: 'en', created_at: 1.minute.ago) }

  def favourite(times, actor_type)
    times.times { Fabricate(:favourite, status: status, account: Fabricate(:account, actor_type: actor_type)) }
  end

  def trending?
    Trends.statuses.add(status, author.id, at_time)
    Trends.statuses.refresh(at_time)
    StatusTrend.exists?(status_id: status.id)
  end

  it 'lets favourites from people make a post trend' do
    favourite(6, 'Person')

    expect(trending?).to be true
  end

  it 'does not count favourites or boosts from bots' do
    favourite(6, 'Service')
    3.times { Fabricate(:status, reblog: status, account: Fabricate(:account, actor_type: 'Application')) }

    expect(trending?).to be false
  end

  describe 'tags' do
    let(:tag) { Fabricate(:tag, name: 'tides', usable: true) }

    def uses(account)
      Trends.tags.register(Fabricate(:status, account: account, tags: [tag]), at_time)
      tag.history.get(at_time).accounts
    end

    it 'does not count a bot on another server' do
      expect(uses(Fabricate(:account, actor_type: 'Service', domain: 'bots.example', uri: 'https://bots.example/users/a'))).to eq 0
    end

    it 'counts a creator of this site and a person elsewhere' do
      expect(uses(author)).to eq 1
      expect(uses(Fabricate(:account, domain: 'people.example', uri: 'https://people.example/users/b'))).to eq 2
    end
  end
end
