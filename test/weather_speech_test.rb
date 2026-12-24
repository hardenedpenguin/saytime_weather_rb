#!/usr/bin/env ruby
# frozen_string_literal: true

require 'fileutils'
require 'tmpdir'

$LOAD_PATH.unshift(File.expand_path('../lib', __dir__))
require 'saytime_weather'

def assert(condition, msg)
  raise msg unless condition
end

def assert_equal(expected, actual, msg = nil)
  raise "#{msg || 'assertion'}: expected #{expected.inspect}, got #{actual.inspect}" unless expected == actual
end

class WeatherSpeechHarness
  include SaytimeWeather::WeatherSpeech

  attr_accessor :options, :config
  attr_reader :errors, :warnings

  def initialize(config = {})
    @options = { verbose: false }
    @config = config
    @errors = []
    @warnings = []
  end

  def tmp_file(name)
    SaytimeWeather::RunContext.scoped_tmp_path(name)
  end

  def error(msg)
    @errors << msg
  end

  def warn(msg)
    @warnings << msg
  end
end

h = WeatherSpeechHarness.new

# --- Sentence text -----------------------------------------------------------

assert_equal('Weather conditions, Partly Cloudy. Temperature, 72 degrees.',
             h.weather_speech_text(72, 'Partly Cloudy', [], 'F'))
assert_equal('Weather conditions, Clear. Temperature, minus 5 degrees.',
             h.weather_speech_text(-5, 'Clear', nil, 'F'))
assert_equal('Current weather. Temperature, 0 degrees.',
             h.weather_speech_text(0, '', [], 'F'), 'no condition')

extras = [
  { 'k' => 'humidity', 'v' => 65 },
  { 'k' => 'feels_like', 'v' => 88.4 },
  { 'k' => 'dewpoint', 'v' => -3 },
  { 'k' => 'wind', 'speed' => 15.2, 'dir' => 'SW', 'gust' => 22 },
  { 'k' => 'pressure', 'v' => 29.92 },
  { 'k' => 'precip', 'v' => 0.25 },
  { 'k' => 'uv', 'v' => 7 },
  { 'k' => 'visibility', 'v' => 10.0 }
]
us = h.weather_speech_text(80, 'Sunny', extras, 'F')
[
  'Humidity, 65 percent.',
  'Feels like, 88 degrees.',
  'Dewpoint, minus 3 degrees.',
  'Wind, from the southwest at 15 miles per hour, gusts 22 miles per hour.',
  'Pressure, 29 point 9 2 inches of mercury.',
  'Precipitation, 0 point 2 5 inches.',
  'U V index, 7.',
  'Visibility, 10 miles.'
].each { |s| assert(us.include?(s), "US speech missing #{s.inspect} in #{us.inspect}") }

metric = h.weather_speech_text(25, 'Sunny', extras, 'C')
[
  'Wind, from the southwest at 15 kilometers per hour, gusts 22 kilometers per hour.',
  'Pressure, 30 hectopascals.',
  'Precipitation, 0 point 2 5 millimeters.',
  'Visibility, 10 kilometers.'
].each { |s| assert(metric.include?(s), "metric speech missing #{s.inspect} in #{metric.inspect}") }

assert_equal('Wind, 10 miles per hour.',
             h.weather_extra_sentence({ 'k' => 'wind', 'speed' => 10, 'gust' => 10 }, 'F'),
             'no direction, gust not above speed')
assert_equal(nil, h.weather_extra_sentence({ 'k' => 'wind', 'speed' => 0 }, 'F'), 'calm wind is skipped')
assert_equal(nil, h.weather_extra_sentence({ 'k' => 'precip', 'v' => 0 }, 'F'), 'zero precip is skipped')
assert_equal(nil, h.weather_extra_sentence({ 'k' => 'humidity', 'v' => 'x' }, 'F'), 'non-numeric skipped')
assert_equal(nil, h.weather_extra_sentence({ 'k' => 'bogus' }, 'F'), 'unknown segment skipped')

# Condition text comes from an API: strip anything that is not plain speakable text.
assert_equal('Light Rain and Snow',
             h.clean_speech_phrase("Light Rain; and `Snow`"),
             'shell metacharacters stripped')
assert_equal('rm -rf /', h.clean_speech_phrase('$(rm -rf /)'), 'command substitution neutralised')
assert_equal('rain', h.clean_speech_phrase("rain\n\n"))

# --- Rendering with a fake asl-tts ------------------------------------------

Dir.mktmpdir do |dir|
  ENV['SAYTIME_TMP'] = dir
  SaytimeWeather::RunContext.begin_run!('speech-test')
  args_log = File.join(dir, 'args.log')

  ok_bin = File.join(dir, 'asl-tts-ok')
  File.write(ok_bin, <<~SH)
    #!/bin/sh
    printf '%s\\n' "$@" > "#{args_log}"
    while [ $# -gt 0 ]; do
      [ "$1" = "-f" ] && base="$2"
      shift
    done
    printf 'FAKE-ULAW' > "$base.ulaw"
  SH
  File.chmod(0o755, ok_bin)

  fail_bin = File.join(dir, 'asl-tts-fail')
  File.write(fail_bin, "#!/bin/sh\nexit 3\n")
  File.chmod(0o755, fail_bin)

  empty_bin = File.join(dir, 'asl-tts-empty')
  File.write(empty_bin, "#!/bin/sh\nexit 0\n")
  File.chmod(0o755, empty_bin)

  # Success: passes text/file/format and optional voice + speed.
  ENV['ASL_TTS_BIN'] = ok_bin
  hv = WeatherSpeechHarness.new('tts_voice' => 'male', 'tts_length_scale' => '0.9')
  assert(hv.tts_available?, 'fake asl-tts should be available')
  out = hv.render_weather_speech('Temperature, 72 degrees.')
  assert(out && File.read(out) == 'FAKE-ULAW', 'rendered file returned')
  assert(out.end_with?('weather-speech.ulaw'), "unexpected path #{out}")
  logged = File.read(args_log).split("\n")
  assert_equal(['-t', 'Temperature, 72 degrees.', '-f', out.sub(/\.ulaw\z/, ''), '-F', 'ulaw', '-v', 'male', '-l', '0.9'],
               logged, 'asl-tts arguments')

  # Invalid voice/speed are ignored with a warning, never passed through.
  hb = WeatherSpeechHarness.new('tts_voice' => 'x; rm -rf /', 'tts_length_scale' => 'fast')
  assert_equal([], hb.tts_option_args, 'invalid options dropped')
  assert_equal(2, hb.warnings.length, 'warned about both invalid options')

  # Failure: non-zero exit -> nil + error.
  ENV['ASL_TTS_BIN'] = fail_bin
  hf = WeatherSpeechHarness.new
  assert_equal(nil, hf.render_weather_speech('hi'), 'failing asl-tts returns nil')
  assert(hf.errors.any? { |e| e.include?('failed to render') }, 'failure reported')

  # Exit 0 but no output file -> nil + error.
  ENV['ASL_TTS_BIN'] = empty_bin
  he = WeatherSpeechHarness.new
  assert_equal(nil, he.render_weather_speech('hi'), 'no output file returns nil')
  assert(he.errors.any? { |e| e.include?('did not produce') }, 'missing output reported')

  # Missing binary -> nil + install hint.
  ENV['ASL_TTS_BIN'] = File.join(dir, 'does-not-exist')
  hm = WeatherSpeechHarness.new
  assert(!hm.tts_available?, 'missing binary is not available')
  assert_equal(nil, hm.render_weather_speech('hi'), 'missing asl-tts returns nil')
  assert(hm.errors.any? { |e| e.include?('asl3-tts') }, 'install hint shown')

  SaytimeWeather::RunContext.cleanup!
  ENV.delete('ASL_TTS_BIN')
  ENV.delete('SAYTIME_TMP')
end

# --- Scratch inputs ----------------------------------------------------------

Dir.mktmpdir do |dir|
  json = File.join(dir, 'extras.json')
  File.write(json, '[{"k":"humidity","v":50}]')
  assert_equal([{ 'k' => 'humidity', 'v' => 50 }], h.read_weather_extras_file(json))
  File.write(json, 'not json')
  assert_equal([], h.read_weather_extras_file(json), 'bad json -> empty')
  assert_equal([], h.read_weather_extras_file(File.join(dir, 'nope')), 'missing -> empty')

  cond = File.join(dir, 'condition.txt')
  File.write(cond, "Partly Cloudy\n")
  assert_equal('Partly Cloudy', h.read_weather_condition_file(cond))
  assert_equal('', h.read_weather_condition_file(File.join(dir, 'nope')))
end

puts 'weather_speech_test: ok'
