# Newest of two readings of a plan limit window. Several sessions, logins and Macs report
# the same limits and some are older: a later window wins, else the higher percentage.
def pick($a; $b):
  if $a == null then $b elif $b == null then $a
  elif $b.resets_at > $a.resets_at + 60 then $b
  elif $b.resets_at < $a.resets_at - 60 then $a
  elif $b.used_percentage >= $a.used_percentage then $b else $a end;
def window: if (.used_percentage | type) == "number" and (.resets_at | type) == "number"
  then {used_percentage, resets_at} else null end;
def merge($a; $b):
  { five_hour: pick($a.five_hour; $b.five_hour | window),
    seven_day: pick($a.seven_day; $b.seven_day | window),
    asof: ([$a.asof // 0, $b.asof // 0] | max) };
