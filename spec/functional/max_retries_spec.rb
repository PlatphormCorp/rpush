require 'functional_spec_helper'

describe 'Max retries' do
  let(:app) { Rpush::Gcm::App.new }
  let(:notification) { Rpush::Gcm::Notification.new }

  before do
    Rpush.config.max_retries = 5
    Rpush::Daemon.common_init

    app.name = 'test'
    app.auth_key = 'abc123'
    app.save!

    notification.app_id = app.id
    notification.registration_ids = ['foo']
    notification.data = { message: 'test' }
  end

  def retry_in_batch(retries, deliver_after = Time.now + 1.minute)
    notification.retries = retries
    notification.save!
    fetched = Rpush::Daemon.store.deliverable_notifications(1).first
    batch = Rpush::Daemon::Batch.new([fetched])
    batch.mark_retryable(fetched, deliver_after)
    batch.notification_processed
    notification.reload
  end

  context 'when the notification has reached max_retries' do
    it 'persists the notification as failed' do
      retry_in_batch(5)
      expect(notification.failed).to eq(true)
    end

    it 'persists when the notification failed' do
      retry_in_batch(5)
      expect(notification.failed_at).not_to be_nil
    end

    it 'persists the max_retries error description' do
      retry_in_batch(5)
      expect(notification.error_description).to eq('Notification failed to be delivered after 5 retries (max: 5).')
    end

    it 'persists the notification as no longer processing' do
      retry_in_batch(5)
      expect(notification.processing).to eq(false)
    end if active_record?
  end

  context 'when the notification has one retry left' do
    it 'persists the notification as retryable' do
      retry_in_batch(4)
      expect(notification.failed).to eq(false)
    end

    it 'persists the last retry once' do
      retry_in_batch(4)
      expect(notification.retries).to eq(5)
    end

    it 'persists when to deliver the last retry' do
      deliver_after = Time.now + 1.minute
      retry_in_batch(4, deliver_after)
      expect(notification.deliver_after.to_i).to eq(deliver_after.to_i)
    end

    it 'persists the notification as no longer processing' do
      retry_in_batch(4)
      expect(notification.processing).to eq(false)
    end if active_record?
  end
end
