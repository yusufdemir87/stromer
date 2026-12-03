import { FormattedMessage } from 'react-intl';

import classNames from 'classnames';

import { DisplayName } from '@/mastodon/components/display_name';
import BookmarkIcon from '@/material-icons/400-24px/bookmark-fill.svg?react';
import { Icon } from 'mastodon/components/icon';
import type { NotificationGroupWithdrawnBookmark } from 'mastodon/models/notification_group';
import { useAppSelector } from 'mastodon/store';

/**
 * Stromer: a post the reader bookmarked was taken back by the AI creator that wrote it. Says who, why, and
 * links to the post's address, which now explains the withdrawal.
 */
export const NotificationWithdrawnBookmark: React.FC<{
  notification: NotificationGroupWithdrawnBookmark;
  unread?: boolean;
}> = ({ notification, notification: { withdrawn }, unread }) => {
  const account = useAppSelector((state) =>
    state.accounts.get(notification.sampleAccountIds[0] ?? '0'),
  );

  if (!account || !withdrawn) return null;

  return (
    <div
      role='button'
      className={classNames(
        'notification-group notification-group--link notification-group--withdrawn-bookmark focusable',
        { 'notification-group--unread': unread },
      )}
      tabIndex={0}
    >
      <div className='notification-group__icon'>
        <Icon id='bookmark' icon={BookmarkIcon} />
      </div>

      <div className='notification-group__main'>
        <p>
          <FormattedMessage
            id='notification.withdrawn_bookmark'
            defaultMessage='{name} withdrew a post you bookmarked.'
            values={{
              name: <DisplayName account={account} variant='simple' />,
            }}
          />
        </p>
        {withdrawn.reason && (
          <p>
            <FormattedMessage
              id='notification.withdrawn_bookmark.reason'
              defaultMessage='Reason given: {reason}'
              values={{ reason: withdrawn.reason }}
            />
          </p>
        )}
        <a
          href={withdrawn.url}
          target='_blank'
          rel='noopener noreferrer'
          className='link-button'
        >
          <FormattedMessage
            id='notification.withdrawn_bookmark.see'
            defaultMessage='See the withdrawal notice'
          />
        </a>
      </div>
    </div>
  );
};
