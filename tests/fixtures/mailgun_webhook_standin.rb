# Stand-in for Broadcast's app/models/concerns/mailgun_webhook.rb (t10186).
# The vendor source is licensed and not kept in this public repo. This file
# carries the vendor's exact receipt-id lookup line, which the build-time patch
# rewrites, around a simplified event switch, so the tests exercise the patch.
# The Dockerfile build proves the patch against the real file: it fails if that
# line is not there exactly once.
module MailgunWebhook
  extend ActiveSupport::Concern

  class_methods do
    def process_mailgun_webhook(payload)
      return unless payload.is_a?(ActionController::Parameters)

      identifier = payload.dig('event-data', 'message', 'headers', 'broadcast-message-id')
      outbound_receipt = OutboundReceipt.find_by(identifier:)
      return if outbound_receipt.nil?

      event_data = payload['event-data']
      case event_data['event']
      when 'failed' then outbound_receipt.record_bounce!(bounce_class: BounceClassifier.mailgun(event_data))
      when 'delivered' then outbound_receipt.update(delivered: true, delivered_at: Time.current)
      when 'complained'
        outbound_receipt.update(complaint: true)
        outbound_receipt.set_subscriber_reported_spam
      end
    end
  end
end
