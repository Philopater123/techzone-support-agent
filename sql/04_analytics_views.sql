-- Analytics views. security_invoker makes the views respect the tables' RLS.

create or replace view techzone_v_daily_kpis
with (security_invoker = true) as
select
  (created_at at time zone 'Africa/Cairo')::date as day,
  count(*) as total_messages,
  count(*) filter (where outcome = 'bot_answered')        as bot_answered,
  count(*) filter (where outcome = 'handoff_requested')   as handoffs,
  count(*) filter (where outcome = 'forwarded_to_staff')  as forwarded_to_staff,
  count(*) filter (where outcome = 'error')               as errors,
  round(100.0 * count(*) filter (where outcome = 'bot_answered')
        / nullif(count(*) filter (where outcome <> 'forwarded_to_staff'), 0), 1)
                                                          as automation_rate_pct,
  round(avg(response_ms) filter (where outcome in ('bot_answered','handoff_requested')))
                                                          as avg_response_ms
from techzone_message_logs
group by 1
order by 1 desc;

create or replace view techzone_v_tool_usage
with (security_invoker = true) as
select tool, count(*) as uses
from techzone_message_logs,
     jsonb_array_elements_text(tools_used) as tool
group by tool
order by uses desc;

create or replace view techzone_v_handoff_stats
with (security_invoker = true) as
select
  count(*) as total_handoffs,
  count(*) filter (where status = 'open') as open_now,
  round(avg(extract(epoch from closed_at - created_at) / 60)
        filter (where status = 'closed'), 1) as avg_minutes_to_close
from techzone_handoffs;
