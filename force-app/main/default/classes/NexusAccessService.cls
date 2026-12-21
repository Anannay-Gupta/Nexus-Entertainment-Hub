/** Checks the running user's direct Nexus grants, including in async transactions. */
public with sharing class NexusAccessService {
    public class DeniedException extends Exception {}
    private static Map<Id, Set<String>> roles = new Map<Id, Set<String>>();

    private static Boolean assigned(String role) {
        Id actor = UserInfo.getUserId();
        if (!roles.containsKey(actor)) {
            Set<String> names = new Set<String>();
            // Only inspect the caller's own role names, never accept a subject ID.
            for (PermissionSetAssignment grantRow : [
                SELECT PermissionSet.Name FROM PermissionSetAssignment
                WHERE AssigneeId = :actor AND IsActive = true AND Assignee.IsActive = true AND PermissionSetGroupId = null
                AND PermissionSet.Name IN ('Nexus_User','Nexus_Admin') WITH SYSTEM_MODE
            ]) {
                names.add(grantRow.PermissionSet.Name);
            }
            roles.put(actor, names);
        }
        return roles.get(actor).contains(role);
    }

    public static Boolean member() {
        return FeatureManagement.checkPermission('Nexus_Access') && assigned('Nexus_User');
    }

    /** Recheck direct membership on every discovery submission, join and poll. */
    public static void requireCurrentMember() {
        roles.remove(UserInfo.getUserId());
        requireMember();
    }

    public static Boolean catalogueManager() {
        return member() && FeatureManagement.checkPermission('Nexus_Manage_Catalogue')
            && assigned('Nexus_Admin');
    }

    public static void requireMember() {
        if (!member()) {
            throw new DeniedException('Nexus membership required.');
        }
    }
}
