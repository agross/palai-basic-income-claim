#!/usr/bin/env ruby
# frozen_string_literal: true

require 'mechanize'
require 'logger'

def dry_run?
  ENV.include?('DRY_RUN')
end

def with_server_retries
  delays = [5, 10, 20]
  begin
    yield
  rescue Mechanize::ResponseCodeError => e
    raise unless (500..599).cover?(e.response_code.to_i) && !delays.empty?

    delay = delays.shift
    warn "HTTP #{e.response_code}, retrying in #{delay}s"
    sleep delay
    retry
  end
end

def login(mechanize)
  user = ENV['PALAI_USER'] || (raise 'PALAI_USER is missing')
  pass = ENV['PALAI_PASSWORD'] || (raise 'PALAI_USER is missing')

  login = with_server_retries { mechanize.get('https://palai.org/u/sign_in') }
  login_form = login.form_with(action: '/u/sign_in')
  login_form.field_with(id: 'user_email').value = user
  login_form.field_with(id: 'user_password').value = pass
  with_server_retries { login_form.submit }
end

def claim_income(dashboard)
  income = with_server_retries { dashboard.link_with(href: %r{/basic_incomes$}).click }

  claim = income.form_with(action: %r{/users/\d+/basic_incomes},
                           method: 'POST')

  unless claim
    warn('No income to claim')
    return if dry_run?

    exit(1)
  end

  with_server_retries { claim.submit } unless dry_run?
end

def report_balance(mechanize, dashboard)
  dashboard = with_server_retries { mechanize.get(dashboard.uri) }

  balance = dashboard.at_css('div.stat .value').text.gsub(/[^\d.]/, '')

  $stdout.puts(balance)
end

def logout(dashboard)
  logout_form = dashboard.form_with(action: '/u/sign_out')
  with_server_retries { logout_form.submit }
end

Mechanize.start do |m|
  dashboard = login(m)
  claim_income(dashboard)
  report_balance(m, dashboard)
  logout(dashboard)
end
