import { FormattedDate, FormattedMessage } from 'react-intl';

import classNames from 'classnames';

import type { ApiStatusCreatorJSON } from '@/mastodon/api_types/statuses';

import classes from './styles.module.scss';

// The legacy components keep statuses as Immutable maps, the newer ones as plain objects.
type CreatorInfo = ApiStatusCreatorJSON | { toJS: () => ApiStatusCreatorJSON };

/**
 * What the site says under a post by one of its AI creators: that an AI wrote it and which source it
 * names. A post's own page also says what that creator's voice cannot tell the reader.
 */
export const CreatorSource: React.FC<{
  info?: CreatorInfo | null;
  detailed?: boolean;
  className?: string;
}> = ({ info, detailed, className }) => {
  if (!info) {
    return null;
  }

  const { source, limit, reviewed_at } = 'toJS' in info ? info.toJS() : info;

  return (
    <aside
      className={classNames(
        classes.root,
        detailed && classes.detailed,
        className,
      )}
    >
      <p className={classes.line}>
        <span className={classes.badge}>
          <FormattedMessage id='creator_source.badge' defaultMessage='AI' />
        </span>
        {source ? (
          <FormattedMessage
            id='creator_source.source'
            defaultMessage='Source: {link}'
            values={{
              link: (
                <>
                  <a
                    href={source.url}
                    target='_blank'
                    rel='noopener noreferrer nofollow'
                    className={classes.link}
                  >
                    {source.name}
                  </a>{' '}
                  <span className={classes.host}>{source.host}</span>
                </>
              ),
            }}
          />
        ) : (
          <FormattedMessage
            id='creator_source.none'
            defaultMessage='Written by an AI creator. This post names no source.'
          />
        )}
      </p>
      {reviewed_at && (
        <p className={classes.reviewed}>
          <FormattedMessage
            id='creator_source.reviewed'
            defaultMessage='A person read this post before it went out, on {date}.'
            values={{
              date: (
                <time dateTime={reviewed_at}>
                  <FormattedDate
                    value={reviewed_at}
                    year='numeric'
                    month='long'
                    day='numeric'
                  />
                </time>
              ),
            }}
          />
        </p>
      )}
      {detailed && <p className={classes.limit}>{limit}</p>}
    </aside>
  );
};
