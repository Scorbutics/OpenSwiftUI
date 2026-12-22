//
//  main.swift
//  HeadlessWasmBrowser
//
//  A WASI reactor: the browser calls its exports (Exports.swift) after `_initialize`; nothing runs at
//  start. Built as a command elsewhere (Linux, for its tests), it does nothing either.
