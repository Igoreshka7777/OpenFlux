import Foundation
let now=Date(timeIntervalSince1970:1_800_000_000)
let one=VKLinkBinding.key("test-password-one-123")!
let two=VKLinkBinding.key("test-password-two-456")!
precondition(one != two && one.count == 64)
precondition(VKLinkBinding.key("short") == nil)
precondition(one == VKLinkBinding.key("test-password-one-123"))
let options=VKSessionHandoff.make(cookieHeader:"remixsid=test; p=test",expiry:now.addingTimeInterval(3600),attempt:"attempt-one",subscription:one,now:now)!
precondition(VKSessionHandoff.read(options,attempt:"attempt-one",subscription:one,now:now) != nil)
precondition(VKSessionHandoff.read(options,attempt:"attempt-two",subscription:one,now:now) == nil)
precondition(VKSessionHandoff.read(options,attempt:"attempt-one",subscription:two,now:now) == nil)
precondition(VKSessionHandoff.read(options,attempt:"attempt-one",subscription:one,now:now.addingTimeInterval(121)) == nil)
precondition(VKSessionHandoff.read(options,attempt:"attempt-one",subscription:one,now:now.addingTimeInterval(-6)) == nil)
precondition(VKSessionHandoff.read(nil,attempt:"attempt-one",subscription:one,now:now) == nil)
precondition(VKSessionHandoff.make(cookieHeader:"bad\r\nheader",expiry:now.addingTimeInterval(100),attempt:"x",subscription:one,now:now) == nil)
precondition(VKSessionHandoff.make(cookieHeader:"test",expiry:now,attempt:"x",subscription:one,now:now) == nil)
precondition(VKSessionHandoff.make(cookieHeader:String(repeating:"x",count:70_000),expiry:now.addingTimeInterval(100),attempt:"x",subscription:one,now:now) == nil)
precondition(VKSessionHandoff.make(cookieHeader:"test",expiry:now.addingTimeInterval(100),attempt:"",subscription:one,now:now) == nil)
precondition(VKSessionHandoff.make(cookieHeader:"test",expiry:now.addingTimeInterval(100),attempt:"x",subscription:"",now:now) == nil)
print("14 subscription-binding and session handoff checks passed")
