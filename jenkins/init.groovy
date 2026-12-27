// For the isolated, loopback-only Windows test controller.
import jenkins.model.Jenkins
import hudson.security.HudsonPrivateSecurityRealm
import hudson.security.FullControlOnceLoggedInAuthorizationStrategy
import org.jenkinsci.plugins.workflow.job.WorkflowJob
import org.jenkinsci.plugins.workflow.cps.CpsFlowDefinition

def j = Jenkins.get()
if (!j.getItem('ParcelGuard')) {
  def realm = new HudsonPrivateSecurityRealm(false)
  realm.createAccount("operator", System.getenv("PG_JENKINS_PASSWORD"))
  j.securityRealm = realm
  def auth = new FullControlOnceLoggedInAuthorizationStrategy()
  auth.allowAnonymousRead = false
  j.authorizationStrategy = auth
  j.setNumExecutors(1)
  j.save()
  def job = j.createProject(WorkflowJob, "ParcelGuard")
  job.definition = new CpsFlowDefinition(new File(System.getenv("PG_SOURCE"), "Jenkinsfile").getText("UTF-8"), true)
  job.save()
  job.scheduleBuild2(2)
}
