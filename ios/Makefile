SWIFT_SOURCE_DIRS := ios/ConversationalAIDemo ios/BroadcastUpload \
	ios/ConversationalAIDemoTests ios/ConversationalAIDemoUITests

.PHONY: format lint

format:
	xcrun swift-format format --configuration .swift-format --in-place --recursive $(SWIFT_SOURCE_DIRS)

lint:
	xcrun swift-format lint --configuration .swift-format --strict --recursive $(SWIFT_SOURCE_DIRS)
	swiftlint lint --config .swiftlint.yml --strict --no-cache
