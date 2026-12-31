// Track allocations across the water, sky and optional hull. Resizing frees
// individual targets early. A failed initialization also releases its objects.
export function resources(gl) {
  const objects = new Map()
  let disposed = false
  function create(kind, ...args) {
    if (disposed) throw Error('Ocean disposed')
    const object = gl['create' + kind](...args)
    if (!object) throw Error('Could not allocate WebGL ' + kind)
    objects.set(object, kind)
    return object
  }
  function release(object) {
    const kind = objects.get(object)
    if (kind) gl['delete' + kind](object)
    objects.delete(object)
  }
  function dispose() {
    disposed = true
    for (const object of objects.keys()) release(object)
  }
  return { create, release, dispose, get disposed() { return disposed } }
}
