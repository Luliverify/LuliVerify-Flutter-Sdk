Pod::Spec.new do |s|
  s.name = 'luliverify_flutter'
  s.version = '0.3.0-dev.1'
  s.summary = 'Local camera guidance for LuliVerify.'
  s.homepage = 'https://github.com/Luliverify/LuliVerify-Flutter-Sdk'
  s.license = { :file => '../LICENSE' }
  s.author = 'LuliVerify'
  s.source = { :path => '.' }
  s.source_files = 'luliverify_flutter/Sources/luliverify_flutter/*.swift'
  s.dependency 'Flutter'
  s.platform = :ios, '13.0'
  s.swift_version = '5.0'
  s.frameworks = 'Vision', 'CoreImage'
end
