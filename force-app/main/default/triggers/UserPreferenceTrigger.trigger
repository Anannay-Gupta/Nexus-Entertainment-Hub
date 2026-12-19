trigger UserPreferenceTrigger on User_Preference__c (before insert, before update) {
    NexusPersonalHandler.prepare(Trigger.new, Trigger.oldMap);
}
