import { Client, Event, Logger, Config, BugsnagStatic, OnErrorCallback } from '@bugsnag/core'

type AfterErrorCb = (err: any, event: Event, logger: Logger) => void;

// the function returned by getPlugin('contextualize'): runs fn with a cloned
// client so that any errors and metadata are scoped to that context
type NodeContextualize = <T>(fn: () => T, onError?: OnErrorCallback) => T

// the function returned by getPlugin('intercept'): wraps a node-style callback
// so that an error passed as its first argument is reported
interface NodeIntercept {
  <A extends any[]>(cb: (...data: A) => void): (err: any, ...data: A) => void
  <A extends any[]>(onError: OnErrorCallback, cb: (...data: A) => void): (err: any, ...data: A) => void
}

// add new call signatures for the getPlugin() method that type the results of
// the plugins @bugsnag/node always loads
declare module '@bugsnag/core' {
  interface Client {
    getPlugin(id: 'contextualize'): NodeContextualize
    getPlugin(id: 'intercept'): NodeIntercept
  }
}

interface NodeConfig extends Config {
  hostname?: string
  onUncaughtException?: AfterErrorCb
  onUnhandledRejection?: AfterErrorCb
  agent?: any
  projectRoot?: string
  sendCode?: boolean
}

interface NodeBugsnagStatic extends BugsnagStatic {
  start(apiKeyOrOpts: string | NodeConfig): Client
  createClient(apiKeyOrOpts: string | NodeConfig): Client
}

declare const Bugsnag: NodeBugsnagStatic

export default Bugsnag
export * from '@bugsnag/core'
export { NodeConfig, NodeContextualize, NodeIntercept }
