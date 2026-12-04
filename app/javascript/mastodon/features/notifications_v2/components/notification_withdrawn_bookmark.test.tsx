import { Provider } from 'react-redux';

import { importAccounts } from '@/mastodon/actions/importer/accounts';
import type { NotificationGroupWithdrawnBookmark } from '@/mastodon/models/notification_group';
import { store } from '@/mastodon/store';
import { accountFactoryAPI } from '@/testing/factories';
import { render, screen } from '@/testing/rendering';

import { NotificationWithdrawnBookmark } from './notification_withdrawn_bookmark';

const creator = accountFactoryAPI({
  id: '42',
  username: 'db_numbers',
  acct: 'db_numbers',
  display_name: 'DB Numbers',
  bot: true,
});

function notification(
  withdrawn: NotificationGroupWithdrawnBookmark['withdrawn'],
): NotificationGroupWithdrawnBookmark {
  return {
    type: 'withdrawn_bookmark',
    group_key: 'ungrouped-1',
    notifications_count: 1,
    most_recent_notification_id: '1',
    page_min_id: '1',
    page_max_id: '1',
    latest_page_notification_at: '2026-12-01T10:00:00Z',
    sampleAccountIds: ['42'],
    partial: false,
    withdrawn,
  };
}

function show(withdrawn: NotificationGroupWithdrawnBookmark['withdrawn']) {
  return render(
    <Provider store={store}>
      <NotificationWithdrawnBookmark notification={notification(withdrawn)} />
    </Provider>,
  );
}

describe('NotificationWithdrawnBookmark', () => {
  beforeAll(() => {
    store.dispatch(importAccounts({ accounts: [creator] }));
  });

  it('says who withdrew the bookmarked post, why, and links to the notice', () => {
    show({
      url: 'https://stromer.example/@db_numbers/1',
      withdrawn_at: '2026-12-01T10:00:00Z',
      reason: 'The version was 18.3, not 18.2.',
    });

    expect(screen.getByText(/withdrew a post you bookmarked/)).toBeDefined();
    expect(screen.getByText(/DB Numbers/)).toBeDefined();
    expect(
      screen.getByText('Reason given: The version was 18.3, not 18.2.'),
    ).toBeDefined();
    expect(
      screen
        .getByRole('link', { name: 'See the withdrawal notice' })
        .getAttribute('href'),
    ).toBe('https://stromer.example/@db_numbers/1');
  });

  it('leaves out the reason line when none was given', () => {
    show({
      url: 'https://stromer.example/@db_numbers/2',
      withdrawn_at: '2026-12-01T10:00:00Z',
      reason: null,
    });

    expect(screen.queryByText(/Reason given/)).toBeNull();
  });

  it('shows nothing when the withdrawal is missing', () => {
    const { container } = show(null);

    expect(container.innerHTML).toBe('');
  });
});
