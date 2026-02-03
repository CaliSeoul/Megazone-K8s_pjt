#!/usr/bin/env python3
import sys, yaml

DROP_META_KEYS = {
  'uid','resourceVersion','generation','creationTimestamp','managedFields','selfLink',
}
DROP_TOP_KEYS = {'status'}

def clean(obj):
    if isinstance(obj, list):
        return [clean(x) for x in obj]
    if isinstance(obj, dict):
        # drop top-level keys like status
        for k in list(obj.keys()):
            if k in DROP_TOP_KEYS:
                obj.pop(k, None)

        # clean metadata
        md = obj.get('metadata')
        if isinstance(md, dict):
            for k in list(md.keys()):
                if k in DROP_META_KEYS:
                    md.pop(k, None)
            # keep annotations/labels/name/namespace
            # also drop kubectl last-applied if wanted? keep it; harmless.
            # drop empty dicts
            if not md:
                obj.pop('metadata', None)

        # recurse
        for k,v in list(obj.items()):
            obj[k] = clean(v)
        return obj
    return obj

if len(sys.argv) < 2:
    print('Usage: sanitize_yaml.py <input.yaml> [output.yaml]', file=sys.stderr)
    sys.exit(2)

inp = sys.argv[1]
out = sys.argv[2] if len(sys.argv) > 2 else None

with open(inp,'r',encoding='utf-8') as f:
    docs = list(yaml.safe_load_all(f))

# if kubectl get -o yaml produced a List with items
if len(docs)==1 and isinstance(docs[0], dict) and 'items' in docs[0] and docs[0].get('kind') in ('List','Table'):
    items = docs[0].get('items') or []
    cleaned = [clean(x) for x in items]
    out_docs = cleaned
else:
    out_docs = [clean(d) for d in docs if d is not None]

stream = yaml.safe_dump_all(out_docs, sort_keys=False)

if out:
    with open(out,'w',encoding='utf-8') as f:
        f.write(stream)
else:
    sys.stdout.write(stream)
