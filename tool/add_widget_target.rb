# Adds the WidgetKit extension (home and lock screen widgets, gym Live
# Activity) to ios/Runner.xcodeproj, without Xcode. Run once:
#   gem install xcodeproj && ruby tool/add_widget_target.rb
require 'xcodeproj'

project_path = File.expand_path('../ios/Runner.xcodeproj', __dir__)
project = Xcodeproj::Project.open(project_path)
name = 'LiveFitnessWidget'
abort "#{name} c'è già" if project.targets.any? { |t| t.name == name }

app = project.targets.find { |t| t.name == 'Runner' }
ext = project.new_target(:app_extension, name, :ios, '16.1', nil, :swift)

group = project.main_group.find_subpath(name, true)
group.set_source_tree('<group>')
group.set_path(name)
swift = group.new_reference('LiveFitnessWidget.swift')
group.new_reference('Info.plist')
group.new_reference('LiveFitnessWidget.entitlements')
ext.add_file_references([swift])
ext.resources_build_phase.add_file_reference(group.new_reference('Assets.xcassets'))
%w[WidgetKit SwiftUI ActivityKit].each do |fw|
  ext.frameworks_build_phase.add_file_reference(project.frameworks_group.new_file("System/Library/Frameworks/#{fw}.framework", :sdk_root))
end

ext.build_configurations.each do |c|
  s = c.build_settings
  s['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.live.livefitness.LiveFitnessWidget'
  s['PRODUCT_NAME'] = '$(TARGET_NAME)'
  s['INFOPLIST_FILE'] = "#{name}/Info.plist"
  s['GENERATE_INFOPLIST_FILE'] = 'NO'
  s['CODE_SIGN_ENTITLEMENTS'] = "#{name}/#{name}.entitlements"
  s['IPHONEOS_DEPLOYMENT_TARGET'] = '16.1'
  s['SWIFT_VERSION'] = '5.0'
  s['TARGETED_DEVICE_FAMILY'] = '1,2'
  s['MARKETING_VERSION'] = '1.0.0'
  s['CURRENT_PROJECT_VERSION'] = '1'
  s['SKIP_INSTALL'] = 'YES'
  s['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@executable_path/Frameworks', '@executable_path/../../Frameworks']
  s['ASSETCATALOG_COMPILER_WIDGET_BACKGROUND_COLOR_NAME'] = ''
  s['CODE_SIGN_STYLE'] = 'Automatic'
end

# embed the extension in the app, before Flutter's "Thin Binary" script
# (after it, Xcode reports a dependency cycle)
app.add_dependency(ext)
embed = project.new(Xcodeproj::Project::Object::PBXCopyFilesBuildPhase)
embed.name = 'Embed Foundation Extensions'
embed.symbol_dst_subfolder_spec = :plug_ins
bf = embed.add_file_reference(ext.product_reference, true)
bf.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
thin = app.build_phases.index { |p| p.respond_to?(:name) && p.name.to_s.include?('Thin Binary') }
app.build_phases.insert(thin || app.build_phases.length, embed)

project.save
puts "Aggiunto #{name}"
