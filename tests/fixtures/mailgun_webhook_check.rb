# Loads a (patched or unpatched) mailgun_webhook.rb with
# minimal stand-ins for Rails, feeds it Mailgun-shaped webhook payloads and
# prints which receipt was looked up and what was recorded. Used by
# tests/unit/test_mailgun_webhook_patch.sh.
#
# Usage: ruby mailgun_webhook_check.rb <path to mailgun_webhook.rb>

module ActiveSupport
  module Concern
    def self.extended(base); end
    def class_methods(&blk) = (@class_methods = blk)
    def included_into(klass) = klass.singleton_class.class_eval(&@class_methods)
  end
end

module ActionController
  class Parameters < Hash; end
end

class Time
  def self.current = now
end

module BounceClassifier
  def self.mailgun(event) = event.dig('delivery-status', 'code') == 550 ? :hard : :soft
end

class Receipt
  attr_reader :calls
  def initialize = (@calls = [])
  def record_bounce!(**kw) = @calls << [:bounce, kw[:bounce_class]]
  def update(attrs) = @calls << [:update, attrs.keys.sort]
  def set_subscriber_reported_spam = @calls << [:spam]
end

class OutboundReceipt
  RECEIPTS = { 'rcpt-123' => Receipt.new }
  def self.find_by(identifier:) = RECEIPTS[identifier]
end

load ARGV.fetch(0)
MailgunWebhook.included_into(OutboundReceipt)

def params(h) = ActionController::Parameters.new.merge!(h)

def event(name, extra = {})
  {
    'event' => name,
    'message' => { 'headers' => { 'message-id' => 'x@email.example', 'to' => 'a@example.com' } },
    'user-variables' => { 'broadcast_message_id' => 'rcpt-123' }
  }.merge(extra)
end

failed = event('failed', 'delivery-status' => { 'code' => 550, 'description' => 'no such user' })
OutboundReceipt.process_mailgun_webhook(params('event-data' => failed))
OutboundReceipt.process_mailgun_webhook(params('event-data' => event('complained')))
OutboundReceipt.process_mailgun_webhook(params('event-data' => event('delivered')))

# An event with no id anywhere (a relayed notice) must still match nothing.
stray = event('failed').tap { |e| e.delete('user-variables') }
OutboundReceipt.process_mailgun_webhook(params('event-data' => stray))

OutboundReceipt::RECEIPTS['rcpt-123'].calls.each { |c| puts c.inspect }
