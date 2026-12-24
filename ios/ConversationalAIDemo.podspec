Pod::Spec.new do |spec|
  spec.name = 'ConversationalAIDemo'
  spec.version = '1.0.0'
  spec.summary = 'Embeddable iOS conversational AI demo.'
  spec.homepage = 'https://code.byted.org/bytertc_i18n/ConversationalAIDemo'
  # The upstream repository does not declare a license.
  spec.license = { :type => 'Unspecified' }
  spec.author = 'BytePlus'
  spec.source = { :path => './' }
  spec.ios.deployment_target = '14.0'
  spec.swift_version = '5.0'
  spec.module_name = 'ConversationalAIDemo'

  demo = 'ConversationalAIDemo'
  spec.source_files = "#{demo}/**/*.swift"
  # The host owns app entry; standalone test targets are outside this root.
  spec.exclude_files = [
    "#{demo}/App/ConversationalAIDemoApp.swift",
    "#{demo}/Diagnostics/**/*"
  ]
  spec.resource_bundles = {
    'ConversationalAI' => ["#{demo}/Assets.xcassets", 'ConversationalAIDemo-Info.plist']
  }
  spec.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
    'SWIFT_ACTIVE_COMPILATION_CONDITIONS' => '$(inherited) VIDEOONE_EMBEDDED'
  }
  spec.frameworks = 'SwiftUI', 'UIKit', 'AVFoundation', 'CoreImage', 'VideoToolbox', 'ReplayKit'
  spec.dependency 'BytePlusRTC', '3.60.103.6100'
  spec.dependency 'BytePlusRTC/ScreenCapture', '3.60.103.6100'
end
