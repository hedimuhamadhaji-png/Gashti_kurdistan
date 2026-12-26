#!/usr/bin/env python3
"""Verify every credited image has a licence + source recorded."""
import json, sys, collections
data = json.load(open('assets/data/image_credits.json'))
bad = [d for d in data if not d.get('licence') or not d.get('source')]
print(len(data), 'images credited')
print(collections.Counter(d['licence'] for d in data))
if bad:
    print('MISSING licence/source:', bad); sys.exit(1)
print('All images have a documented licence and source.')
