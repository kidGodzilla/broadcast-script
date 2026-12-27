# Build-time patch of Broadcast's vendor app/models/concerns/mailgun_webhook.rb.
#
# Broadcast sends its receipt id to Mailgun as v:broadcast_message_id, which
# Mailgun returns in webhooks as event-data.user-variables. The vendor webhook
# reads it only from event-data.message.headers, where Mailgun never puts it,
# so every webhook found no receipt: delivered, bounce and complaint events were
# dropped and bounced or complaining subscribers stayed active (t10186).
#
# Keeps the header lookup and falls back to user-variables. Fails the build if
# the vendor line is not there exactly once, so an upgrade that changes the file
# is looked at instead of silently shipping unpatched.
#
# Usage: ruby mailgun_webhook_user_variables.rb <path to mailgun_webhook.rb>

path = ARGV.fetch(0)
src = File.read(path)

old = "identifier = payload.dig('event-data', 'message', 'headers', 'broadcast-message-id')\n"
new = "identifier = payload.dig('event-data', 'message', 'headers', 'broadcast-message-id') || " \
      "payload.dig('event-data', 'user-variables', 'broadcast_message_id')\n"

count = src.scan(old).size
abort "mailgun_webhook patch: expected the vendor line once in #{path}, found #{count}" unless count == 1

File.write(path, src.sub(old, new))
puts "mailgun_webhook patch: applied to #{path}"
